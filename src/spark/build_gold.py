"""Build and publish Gold ratings by Google Play category and price type."""

import argparse
import filecmp
import os
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from time import perf_counter
from uuid import uuid4
from zoneinfo import ZoneInfo

from pyspark import __version__ as spark_version
from pyspark.sql import SparkSession, functions as F, types as T

SILVER_SCHEMA = T.StructType([
    T.StructField("source_row", T.LongType()),
    T.StructField("app_name", T.StringType()),
    T.StructField("category", T.StringType()),
    T.StructField("app_type", T.StringType()),
    T.StructField("rating", T.DecimalType(6, 4)),
    T.StructField("price_usd", T.DecimalType(12, 2)),
])


def s3_copy(profile, source, target):
    subprocess.run(
        ["aws", "--profile", profile, "s3", "cp", "--only-show-errors", str(source), str(target)],
        check=True,
    )


def namespace():
    path = Path("/var/run/secrets/kubernetes.io/serviceaccount/namespace")
    return path.read_text().strip() if path.is_file() else os.environ.get("ONYXIA_NAMESPACE", "unknown")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("silver_uri", help="S3 URI of the Hop apps.csv object")
    parser.add_argument("gold_prefix", help="S3 prefix for versioned Gold outputs")
    parser.add_argument("--profile", default=os.environ.get("AWS_PROFILE", "default"))
    args = parser.parse_args()
    if not all(uri.startswith("s3://") for uri in (args.silver_uri, args.gold_prefix)):
        parser.error("Both paths must begin with s3://")

    run_id = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid4().hex[:8]
    gold_uri = f"{args.gold_prefix.rstrip('/')}/{run_id}/ratings_by_category.parquet"
    with TemporaryDirectory(prefix="google-play-gold-") as temp:
        work = Path(temp)
        silver_path = work / "apps.csv"
        s3_copy(args.profile, args.silver_uri, silver_path)
        spark = SparkSession.builder.appName("Google Play Gold").getOrCreate()
        spark.sparkContext.setLogLevel("ERROR")
        try:
            started = perf_counter()
            silver = (spark.read.schema(SILVER_SCHEMA)
                      .options(header=True, enforceSchema=False, mode="FAILFAST", multiLine=True,
                               quote='"', escape='"')
                      .csv(silver_path.as_uri())
                      .cache())
            input_count = silver.count()
            invalid = silver.where(
                F.col("source_row").isNull()
                | F.col("category").isNull()
                | ~F.col("category").rlike(r"^[A-Z][A-Z_]*$")
                | F.col("app_type").isNull()
                | ~F.col("app_type").isin("Free", "Paid")
                | F.col("rating").isNull()
                | ~F.col("rating").between(1, 5)
            )
            if input_count == 0 or invalid.limit(1).count():
                raise ValueError("Silver is empty or has invalid grouping/rating fields")

            gold = silver.groupBy("category", "app_type").agg(
                F.count("*").alias("rated_apps"),
                F.round(F.avg("rating"), 4).cast(T.DecimalType(5, 4)).alias("avg_rating"),
            )
            output = work / "gold"
            gold.coalesce(1).write.parquet(output.as_uri())
            verified = spark.read.parquet(output.as_uri())
            groups, applications = verified.agg(F.count("*"), F.sum("rated_apps")).first()
            if applications != input_count:
                raise ValueError(f"Gold counts total {applications}; Silver contains {input_count}")
            categories = verified.select("category").distinct().count()
            game = verified.where(F.col("category") == "GAME").orderBy("app_type").collect()
            elapsed = perf_counter() - started
        finally:
            spark.stop()

        parquet, = output.glob("part-*.parquet")
        s3_copy(args.profile, parquet, gold_uri)
        readback = work / "s3-readback.parquet"
        s3_copy(args.profile, gold_uri, readback)
        if not filecmp.cmp(parquet, readback, shallow=False):
            raise IOError("Gold Parquet read back from S3 differs from Spark output")

    stamp = datetime.now(ZoneInfo("Europe/Paris")).strftime("%Y-%m-%d %H:%M:%S %Z")
    print(f"Onyxia namespace: {namespace()}")
    print(f"Date: {stamp}")
    print(f"PySpark {spark_version} / Google Play Gold - SUCCESS ({elapsed:.2f} s)")
    print(f"Silver: {input_count:,} apps | Gold: {groups} groups, {categories} categories")
    print("\nGAME       Type       Rated apps    Average rating")
    for row in game:
        print(f"           {row.app_type:<10} {row.rated_apps:>10}    {row.avg_rating:.4f}")
    print(f"\nSilver input: {args.silver_uri}")
    print(f"Gold Parquet: {gold_uri}")
    print("Gold on S3: downloaded and verified byte for byte.")


if __name__ == "__main__":
    main()

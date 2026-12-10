import subprocess
import time
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from pyspark.sql import SparkSession, functions as F

RAW_URI = "s3://user-m-guermonprez-ece/bigdata_project/raw/googleplaystore.csv"
PARQUET_URI = "s3://user-m-guermonprez-ece/bigdata_project/benchmark/googleplaystore.parquet"
WORK = Path("/tmp/benchmark")
CSV_PATH = WORK / "googleplaystore.csv"
PARQUET_DIR = WORK / "parquet"
RUNS = 5


def aws_copy(source, target):
    subprocess.run(["aws", "s3", "cp", "--only-show-errors", str(source), str(target)], check=True)


def read_csv(spark):
    df = spark.read.csv(CSV_PATH.as_uri(), header=True, quote='"', escape='"')
    return df.toDF(*[c.replace(" ", "_") for c in df.columns])


def read_parquet(spark):
    return spark.read.parquet(PARQUET_DIR.as_uri())


def game_ratings(df):
    clean = (
        df.filter(F.col("Category").rlike("^[A-Z][A-Z_]*$"))
        .filter(F.trim(F.coalesce(F.col("Android_Ver"), F.lit(""))) != "")
        .dropDuplicates()
        .withColumn("rating_value", F.trim(F.col("Rating")).cast("double"))
        .filter(F.col("rating_value").between(1, 5))
        .filter(F.col("Type").isin("Free", "Paid"))
    )
    return (
        clean.filter(F.col("Category") == "GAME")
        .groupBy("Type")
        .agg(F.round(F.avg("rating_value"), 4).alias("avg_rating"), F.count("*").alias("rated_apps"))
        .orderBy("Type")
        .collect()
    )


def measure(spark, name, reader):
    game_ratings(reader(spark))
    times = []
    for _ in range(RUNS):
        start = time.perf_counter()
        result = game_ratings(reader(spark))
        times.append(time.perf_counter() - start)
    print(f"{name:<8} result: {[(r.Type, r.avg_rating, r.rated_apps) for r in result]}")
    print(f"{name:<8} time over {RUNS} runs: mean {sum(times) / RUNS:.3f} s, min {min(times):.3f} s, max {max(times):.3f} s")


def main():
    WORK.mkdir(exist_ok=True)
    aws_copy(RAW_URI, CSV_PATH)
    spark = SparkSession.builder.appName("benchmark-csv-parquet").getOrCreate()
    spark.sparkContext.setLogLevel("ERROR")
    try:
        read_csv(spark).coalesce(1).write.mode("overwrite").parquet(PARQUET_DIR.as_uri())
        parquet_file, = PARQUET_DIR.glob("part-*.parquet")
        namespace = Path("/var/run/secrets/kubernetes.io/serviceaccount/namespace").read_text().strip()
        print(f"Onyxia namespace: {namespace}")
        print(f"Date: {datetime.now(ZoneInfo('Europe/Paris')).strftime('%Y-%m-%d %H:%M:%S %Z')}")
        print(f"Size     CSV: {CSV_PATH.stat().st_size} bytes | Parquet: {parquet_file.stat().st_size} bytes")
        measure(spark, "CSV", read_csv)
        measure(spark, "Parquet", read_parquet)
    finally:
        spark.stop()
    aws_copy(parquet_file, PARQUET_URI)
    print(f"Parquet uploaded to {PARQUET_URI}")


if __name__ == "__main__":
    main()
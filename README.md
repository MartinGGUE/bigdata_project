# Big Data project – Free vs paid apps on Google Play

## Authors

GUERMONPREZ Martin (GitHub: MartinGGUE, MartinGUUE) · CHUPIN Simon

## Prerequisites

- Onyxia account with your own S3 bucket, plus a **VS Code PySpark** service (tested with PySpark 4.1.1, AWS CLI, DuckDB) and a **hop-web** service (Apache Hop 2.19.0, project `hop-project`, run configuration `local`) in the same namespace. [Hop deployment](k8s/README.md)
- The AWS CLI `default` profile must use your Onyxia S3 credentials. In the VS Code terminal:
  `aws configure set aws_access_key_id "$AWS_ACCESS_KEY_ID" && aws configure set aws_secret_access_key "$AWS_SECRET_ACCESS_KEY" && aws configure set aws_session_token "$AWS_SESSION_TOKEN"`

## Dataset

[Google Play Store Apps](https://www.kaggle.com/datasets/lava18/google-play-store-apps) by Lavanya Gupta · License: CC BY-SA 4.0 · Downloaded on 9 December 2026 · 1,360,155 bytes (10,841 rows, 13 columns) · Raw file: [data/raw/googleplaystore.csv](data/raw/googleplaystore.csv)

## Problem statement

Are free apps rated higher than paid apps in the same Google Play category? For each category, we compare the average rating and the number of rated apps for both types.

## S3 paths

- Raw: `s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv`
- Silver (Hop): `s3://user-s-chupin-ece/google-play/silver/hop/20261209T132429Z-MQ3HxLCM/` (`apps.csv`, `rejected.csv`)
- Gold (PySpark): `s3://user-s-chupin-ece/google-play/gold/pyspark/20261210T114540Z-cc5f2c92/ratings_by_category.parquet`
- Check and benchmark: `s3://user-m-guermonprez-ece/bigdata_project/` (`raw/`, `gold_from_simon/`, `benchmark/`)

## How to reproduce

Run this in the VS Code PySpark terminal. Our bucket names are also written in `src/verification.sql` and `src/benchmark_csv_parquet.py`, so change them if you use your own.

**1. Get the code and upload the raw file**

```bash
git clone https://github.com/MartinGGUE/bigdata_project.git && cd bigdata_project
aws s3 cp data/raw/googleplaystore.csv s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv
```

**2. Run Hop, then set `SILVER_URI` to the `apps.csv` URI it prints and run Spark.**

```bash
bash src/hop/run-google-play.sh s3://user-s-chupin-ece/google-play
spark-submit --master 'local[2]' src/spark/build_gold.py "$SILVER_URI" s3://user-s-chupin-ece/google-play/gold/pyspark
```

**3. Transfer Gold privately, then run DuckDB and the benchmark.**

Simon sets `GOLD_URI` to the S3 URI printed by Spark, hashes the object directly and checks the downloaded copy:

```bash
(set -o pipefail; aws s3 cp "$GOLD_URI" - | sha256sum)
mkdir -p ~/work/transfert-gold
aws s3 cp "$GOLD_URI" ~/work/transfert-gold/ratings_by_category.parquet
sha256sum ~/work/transfert-gold/ratings_by_category.parquet
```

Simon downloads the verified file via VS Code and sends it privately to Martin with the SHA-256 and exact S3 URI. Martin checks that the received file has the same SHA-256, then uploads it from his Onyxia terminal to his own bucket. In the following commands, `GOLD_LOCAL` is the path to the received file in that terminal.

```bash
aws s3 cp data/raw/googleplaystore.csv s3://user-m-guermonprez-ece/bigdata_project/raw/googleplaystore.csv
aws s3 cp "$GOLD_LOCAL" s3://user-m-guermonprez-ece/bigdata_project/gold_from_simon/ratings_by_category.parquet
duckdb < src/verification.sql
spark-submit --master 'local[2]' src/benchmark_csv_parquet.py
```

DuckDB should show GAME Free = 4.2742 (997 apps), Paid = 4.3727 (77 apps) and `identical = true`.

**Restart:** each Hop or Spark run writes to a new folder, so you can simply run it again. If S3 says `InvalidAccessKeyId`, refresh the Onyxia S3 credentials in the AWS CLI profile.

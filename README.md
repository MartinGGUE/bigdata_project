# Big Data project – Free vs paid apps on Google Play

## Authors

- GUERMONPREZ Martin (GitHub accounts: MartinGGUE and MartinGUUE)
- CHUPIN Simon

## Prerequisites

- An Onyxia account with your own S3 bucket. The AWS CLI `default` profile must use the S3 credentials given by Onyxia.
- A **VS Code PySpark** service (PySpark 4.3.0, AWS CLI and DuckDB CLI are already installed).
- A **hop-web** service (Apache Hop 2.19.0, project `hop-project`) in the same namespace.

## Dataset

- **Name:** Google Play Store Apps, by Lavanya Gupta
- **URL:** https://www.kaggle.com/datasets/lava18/google-play-store-apps
- **License:** CC BY-SA 4.0
- **Downloaded on:** 9 December 2026
- **Size:** 1,360,155 bytes (10,841 rows, 13 columns). The raw file is in [data/raw/googleplaystore.csv](data/raw/googleplaystore.csv). SHA-256: `3e438f48161961933d26e99a8d9fc8ed79edfaa9fb34f8838e1ab4ec7a9fab91`

## Problem statement

Are free apps rated higher than paid apps in the same Google Play category? For each category, we compare the average rating and the number of rated apps for both types.

## S3 paths

| Data | Path |
|---|---|
| Raw | `s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv` |
| Silver (Hop) | `s3://user-s-chupin-ece/google-play/silver/hop/20261209T132429Z-MQ3HxLCM/` (`apps.csv`, `rejected.csv`) |
| Gold (PySpark) | `s3://user-s-chupin-ece/google-play/gold/pyspark/20261210T114540Z-cc5f2c92/ratings_by_category.parquet` |
| Verification and benchmark | `s3://user-m-guermonprez-ece/bigdata_project/` (`raw/`, `gold_from_simon/`, `benchmark/`) |

## How to reproduce

All commands run in the VS Code PySpark terminal. Our bucket names are written in the commands and at the top of `src/verification.sql` and `src/benchmark_csv_parquet.py`: replace them with yours.

0. Get the code:

```bash
git clone https://github.com/MartinGGUE/bigdata_project.git
cd bigdata_project
```

1. Upload the raw CSV to S3 and check its hash:

```bash
aws s3 cp data/raw/googleplaystore.csv s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv
aws s3 cp s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv - | sha256sum
```

2. Clean the data with Hop (raw → silver). The script prints the path of the new `apps.csv`:

```bash
bash src/hop/run-google-play.sh s3://user-s-chupin-ece/google-play
```

3. Build the gold table with PySpark (silver → gold). The script prints the path of the new gold file:

```bash
spark-submit --master 'local[2]' src/spark/build_gold.py <apps.csv path> s3://user-s-chupin-ece/google-play/gold/pyspark
```

4. Copy the raw and gold files to the bucket used for the check, then run DuckDB (expected: Free 4.2742 / 997, Paid 4.3727 / 77, `identical = true`):

```bash
aws s3 cp data/raw/googleplaystore.csv s3://user-m-guermonprez-ece/bigdata_project/raw/googleplaystore.csv
aws s3 cp <gold path from step 3> s3://user-m-guermonprez-ece/bigdata_project/gold_from_simon/ratings_by_category.parquet
duckdb < src/verification.sql
```

5. Compare CSV and Parquet with PySpark:

```bash
spark-submit --master 'local[2]' src/benchmark_csv_parquet.py
```

**Restart:** each Hop or Spark run writes to a new folder, so you can just run it again. If you get `InvalidAccessKeyId`, your S3 credentials expired: restart the VS Code service.

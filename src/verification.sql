CREATE SECRET onyxia_s3 (
    TYPE s3,
    KEY_ID getenv('AWS_ACCESS_KEY_ID'),
    SECRET getenv('AWS_SECRET_ACCESS_KEY'),
    SESSION_TOKEN getenv('AWS_SESSION_TOKEN'),
    ENDPOINT getenv('AWS_S3_ENDPOINT'),
    REGION getenv('AWS_DEFAULT_REGION'),
    URL_STYLE 'path'
);

CREATE TABLE raw AS
SELECT * FROM read_csv(
    's3://user-m-guermonprez-ece/bigdata_project/raw/googleplaystore.csv',
    header = true,
    all_varchar = true,
    null_padding = true
);

CREATE TABLE clean AS
SELECT DISTINCT *
FROM raw
WHERE "Type" IN ('Free', 'Paid')
  AND "Rating" IS NOT NULL
  AND "Rating" <> 'NaN'
  AND TRY_CAST("Rating" AS DOUBLE) BETWEEN 0 AND 5;

SELECT
    "Type" AS app_type,
    ROUND(AVG(CAST("Rating" AS DOUBLE)), 4) AS avg_rating,
    COUNT(*) AS rated_apps
FROM clean
WHERE "Category" = 'GAME'
GROUP BY "Type"
ORDER BY "Type";
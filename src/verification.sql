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

CREATE TABLE wellformed AS
SELECT * FROM raw
WHERE regexp_full_match(coalesce("Category", ''), '[A-Z][A-Z_]*')
  AND trim(coalesce("Android Ver", '')) <> '';

CREATE TABLE dedup AS
SELECT DISTINCT * FROM wellformed;

CREATE TABLE rated AS
SELECT *, TRY_CAST(trim("Rating") AS DOUBLE) AS rating_value
FROM dedup
WHERE upper(trim(coalesce("Rating", ''))) <> 'NAN'
  AND TRY_CAST(trim("Rating") AS DOUBLE) BETWEEN 1 AND 5;

CREATE TABLE priced AS
SELECT *, CAST(replace(trim("Price"), '$', '') AS DOUBLE) AS price_value
FROM rated
WHERE regexp_full_match(trim(coalesce("Price", '')), '\$?[0-9]+(\.[0-9]{1,2})?');

CREATE TABLE clean AS
SELECT * FROM (
    SELECT *,
        CASE WHEN price_value = 0 THEN 'Free' ELSE 'Paid' END AS derived_type,
        CASE
            WHEN trim(coalesce("Type", '')) IN ('', 'NaN')
                THEN CASE WHEN price_value = 0 THEN 'Free' ELSE 'Paid' END
            ELSE trim("Type")
        END AS app_type
    FROM priced
)
WHERE app_type = derived_type;

SELECT
    (SELECT count(*) FROM raw) AS raw_rows,
    (SELECT count(*) FROM raw) - (SELECT count(*) FROM wellformed) AS malformed,
    (SELECT count(*) FROM wellformed) - (SELECT count(*) FROM dedup) AS duplicates,
    (SELECT count(*) FROM dedup) - (SELECT count(*) FROM rated) AS invalid_ratings,
    (SELECT count(*) FROM rated) - (SELECT count(*) FROM clean) AS invalid_price_or_type,
    (SELECT count(*) FROM clean) AS kept_rows;

SELECT
    app_type,
    ROUND(AVG(rating_value), 4) AS avg_rating,
    COUNT(*) AS rated_apps
FROM clean
WHERE "Category" = 'GAME'
GROUP BY app_type
ORDER BY app_type;
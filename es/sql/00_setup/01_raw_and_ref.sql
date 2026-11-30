-- 00_setup / 01_raw_and_ref.sql
-- Purpose : expose the processed SEC files and the reference tables to SQL.
-- Input   : data/processed/<table>/<quarter>.parquet (from python/download_sec.py)
--           data/processed/prices.csv (from python/download_prices.py)
--           data/ref/*.csv (hand-built, one source per row)
-- Output  : views raw_sub, raw_num, raw_tag, raw_pre, raw_prices and tables ref_*
-- Note    : raw_* keep every column as text, exactly as the SEC publishes it.
--           Types, filters and cleaning start in Q03 (your code).

CREATE OR REPLACE VIEW raw_sub AS
SELECT *, regexp_extract(filename, '(\d{4}q\d)', 1) AS source_quarter
FROM read_parquet('data/processed/sub/*.parquet', filename = true);

CREATE OR REPLACE VIEW raw_num AS
SELECT *, regexp_extract(filename, '(\d{4}q\d)', 1) AS source_quarter
FROM read_parquet('data/processed/num/*.parquet', filename = true);

CREATE OR REPLACE VIEW raw_tag AS
SELECT *, regexp_extract(filename, '(\d{4}q\d)', 1) AS source_quarter
FROM read_parquet('data/processed/tag/*.parquet', filename = true);

CREATE OR REPLACE VIEW raw_pre AS
SELECT *, regexp_extract(filename, '(\d{4}q\d)', 1) AS source_quarter
FROM read_parquet('data/processed/pre/*.parquet', filename = true);

CREATE OR REPLACE VIEW raw_prices AS
SELECT * FROM read_csv('data/processed/prices.csv', header = true);

CREATE OR REPLACE TABLE ref_company           AS SELECT * FROM read_csv('data/ref/ref_company.csv', header = true);
CREATE OR REPLACE TABLE ref_useful_life       AS SELECT * FROM read_csv('data/ref/ref_useful_life.csv', header = true);
CREATE OR REPLACE TABLE ref_tag_map           AS SELECT * FROM read_csv('data/ref/ref_tag_map.csv', header = true, all_varchar = true);
CREATE OR REPLACE TABLE ref_lease_commitments AS SELECT * FROM read_csv('data/ref/ref_lease_commitments.csv', header = true, all_varchar = true);
CREATE OR REPLACE TABLE ref_earnings_dates    AS SELECT * FROM read_csv('data/ref/ref_earnings_dates.csv', header = true, all_varchar = true);
CREATE OR REPLACE TABLE ref_amzn_segments     AS SELECT * FROM read_csv('data/ref/ref_amzn_segments.csv', header = true);  -- nota de segmentos de los 10-K de Amazon (a mano, con enlace)
CREATE OR REPLACE TABLE ref_amzn_latest       AS SELECT * FROM read_csv('data/ref/ref_amzn_latest.csv', header = true);       -- 3T 2026 a mano (nota de resultados): el zip de la SEC aún no lo trae
CREATE OR REPLACE TABLE ref_amzn_commitments  AS SELECT * FROM read_csv('data/ref/ref_amzn_commitments.csv', header = true);  -- compromisos firmados, nota 7 del 10-K 2025

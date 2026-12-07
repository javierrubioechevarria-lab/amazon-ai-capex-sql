-- 00_setup / 01_raw_and_ref.sql
-- Para qué : dejar los archivos de la SEC ya procesados y las tablas de referencia accesibles desde SQL.
-- Entrada  : data/processed/<tabla>/<trimestre>.parquet (de python/download_sec.py)
--            data/processed/prices.csv (de python/download_prices.py)
--            data/ref/*.csv (hechas a mano, una fuente por fila)
-- Salida   : vistas raw_sub, raw_num, raw_tag, raw_pre, raw_prices y tablas ref_*
-- Nota     : las raw_* guardan todas las columnas como texto, tal como las publica la SEC.
--            Los tipos, filtros y la limpieza empiezan en Q03.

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
CREATE OR REPLACE TABLE ref_amzn_segments     AS SELECT * FROM read_csv('data/ref/ref_amzn_segments.csv', header = true);  -- nota de segmentos de los 10-K de Amazon (a mano, con enlace)
CREATE OR REPLACE TABLE ref_amzn_latest       AS SELECT * FROM read_csv('data/ref/ref_amzn_latest.csv', header = true);       -- 3T 2026 a mano (nota de resultados): el zip de la SEC aún no lo trae
CREATE OR REPLACE TABLE ref_amzn_commitments  AS SELECT * FROM read_csv('data/ref/ref_amzn_commitments.csv', header = true);  -- compromisos firmados, nota 7 del 10-K 2025

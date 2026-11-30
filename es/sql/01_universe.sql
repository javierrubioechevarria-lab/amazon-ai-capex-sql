-- =====================================================================================
-- 01_universe.sql  ·  Universo de informes
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Antes de calcular nada hay que saber qué informes tenemos de cada empresa.
--   Pregunta: ¿tengo exactamente un informe por empresa y periodo, y qué cobertura temporal?
--   Si aquí hay huecos o duplicados, todo lo que venga después estará mal.
--
-- ENTRADA : raw_sub (un informe por fila, todo como texto) y ref_company (nuestras empresas)
-- SALIDA  : q01_filings           -> un informe por fila, ya con tipos correctos
--           q01_universe          -> una fila por empresa: cuántos informes, de qué tipo, desde/hasta
--           q01_duplicate_periods -> empresa-periodo con más de un informe (para investigarlos)
-- TÉCNICAS: JOIN con conversión de tipos, LEFT JOIN, agregación condicional (COUNT FILTER),
--           GROUP BY + HAVING, STRING_AGG
-- HALLAZGOS (ver docs/decision_log.md):
--   * 8-K y 11-K no son cuentas de la empresa -> se excluyen en Q03.
--   * Google Inc (CIK 1288776) presentó las cuentas hasta la creación de Alphabet en oct. 2015.
--   * El 10-Q de sep. 2015 está dos veces (Google Inc y Alphabet) -> se queda el de Alphabet.
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOQUE 1 · q01_filings: los informes de nuestras empresas, con tipos correctos
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_filings AS                    -- crea (o reemplaza) la tabla de salida
SELECT
    c.ticker,                                             -- ticker (GOOGL agrupa Google Inc y Alphabet)
    TRY_CAST(s.cik AS BIGINT)            AS cik,          -- código SEC de quien presenta; texto -> número
    s.adsh,                                               -- número de registro: identificador único del informe
    s.form,                                               -- tipo de documento: 10-K, 10-Q, 8-K, 11-K...
    strptime(s.period, '%Y%m%d')::DATE   AS period_end,   -- fecha de cierre del informe; '20250930' -> fecha
    s.fy,                                                 -- año fiscal tal como lo etiqueta la empresa
    s.fp,                                                 -- periodo fiscal: Q1, Q2, Q3 o FY
    strptime(s.filed, '%Y%m%d')::DATE    AS filed_date,   -- día en que el informe llegó a la SEC
    s.prevrpt,                                            -- 1 si un informe posterior lo sustituyó
    s.source_quarter                                      -- de qué zip trimestral de la SEC viene
FROM raw_sub AS s                                         -- tabla de informes en bruto
JOIN ref_company AS c                                     -- solo nos interesan nuestras empresas
  ON TRY_CAST(s.cik AS BIGINT) = c.cik;                   -- TRY_CAST: si no se puede convertir, NULL en vez de error


-- -------------------------------------------------------------------------------------
-- BLOQUE 2 · q01_universe: una fila por empresa con su cobertura
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_universe AS
SELECT
    c.ticker,                                                         -- empresa
    c.role,                                                           -- papel: spender / supplier / control
    COUNT(f.adsh)                                       AS n_filings,     -- total de informes (ignora NULL)
    COUNT(*) FILTER (WHERE f.form = '10-K')             AS n_10k,         -- informes anuales
    COUNT(*) FILTER (WHERE f.form = '10-Q')             AS n_10q,         -- informes trimestrales
    COUNT(*) FILTER (WHERE f.form LIKE '%/A')           AS n_amendments,  -- enmiendas (10-K/A, 10-Q/A)
    COUNT(*) FILTER (WHERE f.form NOT IN ('10-K', '10-Q')
                       AND f.form NOT LIKE '%/A')       AS n_other_forms, -- otros documentos (8-K, 11-K...)
    MIN(f.period_end)                                   AS first_period,  -- primer periodo cubierto
    MAX(f.period_end)                                   AS last_period,   -- último periodo cubierto
    MAX(f.filed_date)                                   AS last_filed     -- último informe recibido
FROM (SELECT DISTINCT ticker, role FROM ref_company) AS c  -- DISTINCT: GOOGL tiene dos CIK y no debe contar doble
LEFT JOIN q01_filings AS f                                 -- LEFT: una empresa sin informes saldría con ceros
  ON f.ticker = c.ticker
GROUP BY c.ticker, c.role                                  -- una fila por empresa
ORDER BY c.ticker;


-- -------------------------------------------------------------------------------------
-- BLOQUE 3 · q01_duplicate_periods: empresa-periodo con más de un informe
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_duplicate_periods AS
SELECT
    ticker,
    period_end,
    COUNT(*)                                            AS n_filings,     -- informes para ese periodo
    STRING_AGG(form || ' filed ' || filed_date::VARCHAR || ' (cik ' || cik::VARCHAR || ')',
               ' | ' ORDER BY filed_date)               AS filings        -- los informes en conflicto, en una celda
FROM q01_filings
GROUP BY ticker, period_end                                -- agrupa por empresa y fecha de cierre
HAVING COUNT(*) > 1                                        -- HAVING filtra grupos (WHERE filtraría filas)
ORDER BY ticker, period_end;

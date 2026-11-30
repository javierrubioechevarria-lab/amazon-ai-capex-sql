-- =====================================================================================
-- 03_clean_facts.sql  ·  Una sola cifra válida por empresa, concepto y periodo
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   La tabla num tiene cada cifra repetida muchas veces: un 10-K trae el año actual y los dos
--   anteriores, cada 10-Q trae el trimestre del año pasado como comparativo, y si la empresa
--   reexpresa una cifra aparecen dos versiones. Además hay cifras de segmentos y de filiales
--   que no son el total consolidado. Aquí nos quedamos con UNA cifra por
--   (empresa, concepto, fecha de cierre, duración).
--
-- ENTRADA : raw_num, q01_filings, ref_tag_map
-- SALIDA  : stg_fact -> ticker, concept, statement, ddate, qtrs, value, priority, filed_date, adsh, tag
-- TÉCNICAS: CTE encadenadas, conversión de tipos, JOIN con tabla de mapeo, QUALIFY + ROW_NUMBER
--
-- REGLAS (y por qué)
--   1. Solo 10-K y 10-Q (y enmiendas): 8-K y 11-K no son cuentas de la empresa (ver Q01).
--   2. Solo USD, sin segmento y sin coregistrante: queremos el total consolidado.
--   3. Duración coherente con el tipo de estado: saldos (balance, qtrs = 0) para BS;
--      flujos (qtrs de 1 a 4 trimestres) para IS y CF.
--   4. Si hay varias candidatas para la misma clave, gana:
--        a) la etiqueta de mayor prioridad del mapa (la definición que queremos),
--        b) dentro de ella, la versión más reciente (incorpora reexpresiones),
--        c) si empatan, la de Alphabet sobre Google Inc (sucesora sobre predecesora).
--      Coste de la regla b): no vemos lo que el mercado sabía en cada momento (importa en Q12).
-- =====================================================================================

CREATE OR REPLACE TABLE stg_fact AS
WITH
filings AS (                                              -- informes válidos (regla 1)
    SELECT adsh, ticker, cik, form, filed_date
    FROM q01_filings
    WHERE form IN ('10-K', '10-Q', '10-K/A', '10-Q/A')
),
facts AS (                                                -- cifras con tipos correctos (regla 2)
    SELECT
        n.adsh,
        n.tag,
        strptime(n.ddate, '%Y%m%d')::DATE   AS ddate,     -- fecha de fin del periodo de la cifra
        CAST(n.qtrs AS INTEGER)             AS qtrs,      -- 0 = saldo; 1..4 = nº de trimestres que cubre
        CAST(n.value AS DOUBLE)             AS value      -- importe en dólares
    FROM raw_num AS n
    WHERE n.uom = 'USD'                                   -- solo importes monetarios en dólares
      AND COALESCE(n.segments, '') = ''                   -- sin desglose por segmento (total consolidado)
      AND COALESCE(n.coreg, '') = ''                      -- sin coregistrante (no cifras de filiales)
      AND n.value IS NOT NULL                             -- descarta celdas vacías
),
tagmap AS (                                               -- mapa concepto -> etiqueta con su prioridad
    SELECT concept, ticker, tag, CAST(priority AS INTEGER) AS priority, statement
    FROM ref_tag_map
),
matched AS (                                              -- cada cifra traducida a su concepto
    SELECT
        f.ticker,
        t.concept,
        t.statement,
        x.ddate,
        x.qtrs,
        x.value,
        t.priority,
        f.filed_date,
        f.cik,
        x.adsh,
        x.tag
    FROM facts AS x
    JOIN filings AS f ON f.adsh = x.adsh                  -- deja solo cifras de informes válidos
    JOIN tagmap AS t                                      -- deja solo etiquetas que nos interesan
      ON t.ticker = f.ticker
     AND t.tag    = x.tag
    WHERE (t.statement = 'BS' AND x.qtrs = 0)             -- regla 3: el balance son saldos...
       OR (t.statement <> 'BS' AND x.qtrs BETWEEN 1 AND 4) -- ...y resultados y flujos, duraciones
)
SELECT
    ticker, concept, statement, ddate, qtrs, value, priority, filed_date, cik, adsh, tag
FROM matched
QUALIFY ROW_NUMBER() OVER (                               -- QUALIFY filtra por el resultado de una ventana
    PARTITION BY ticker, concept, ddate, qtrs             -- una cifra por esta clave...
    ORDER BY priority ASC,                                -- ...gana la etiqueta preferida (regla 4a)
             filed_date DESC,                             -- ...luego la versión más reciente (4b)
             (cik = 1288776) ASC                          -- ...y Alphabet antes que Google Inc (4c): FALSE < TRUE
) = 1;

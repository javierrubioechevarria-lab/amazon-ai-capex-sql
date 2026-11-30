-- =====================================================================================
-- 09_dep_cohort_model.sql  ·  H2b: ¿qué vida útil explica la amortización publicada?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   El corazón del proyecto. Se reconstruye la amortización a partir del capex con un
--   modelo de COHORTES: lo invertido en cada trimestre se amortiza a partes iguales durante
--   L trimestres, empezando después de un retraso de construcción D (un centro de datos no
--   se amortiza hasta que entra en servicio):
--
--       amortización_modelo(t) = SUMA de capex(t-D-L) ... capex(t-D-1), dividida entre L
--
--   Se prueban todas las combinaciones de D (0 a 12 trimestres) y L (3 a 15 años) y se elige
--   la que mejor reproduce la amortización publicada desde 2021 (menor error porcentual
--   medio). Esa L es la "vida útil implícita": una media mezclada de terrenos, edificios y
--   servidores, NO la vida de un servidor. Sirve para comparar empresas y para proyectar (Q10).
--
-- HISTORIA DISPONIBLE
--   Los zips de la SEC empiezan en 2009 (XBRL obligatorio desde mediados de 2009) y cada 10-K trae
--   3 años de flujos: hay capex ANUAL desde 2007. Donde no hay trimestre, se usa anual / 4 (supuesto
--   declarado). Con historia desde 2007 y calibración desde 2021, retraso + vida <= 56 trimestres.
--
-- IDENTIFICABILIDAD (pregunta de entrevista: "¿cómo de fiable es tu vida implícita?")
--   Si muchas combinaciones distintas dan casi el mismo error, los datos no permiten distinguir
--   entre ellas. mart_implied_life guarda cuántas combinaciones quedan a menos de 1 punto del mejor
--   error y el rango de vidas útiles que cubren. Rango estrecho = parámetro bien identificado.
--
-- ENTRADA : core_fact_fq, core_fact_annual, ref_company
-- SALIDA  : mart_capex_series -> serie trimestral de capex (y amortización publicada) desde 2007
--           mart_dep_fit      -> error del modelo para cada combinación (retraso, vida útil)
--           mart_amzn_dep_fit_annual -> Amazon calibrada contra la amortización del inmovilizado (10-K)
--           mart_implied_life -> mejor combinación por empresa (+ identificabilidad)
--           mart_dep_model    -> amortización modelo vs publicada, trimestre a trimestre
-- TÉCNICAS: generate_series y range como tablas, CROSS JOIN para la rejilla de parámetros,
--           self-join con ventana de longitud variable (no cabe en un ROWS BETWEEN fijo),
--           HAVING para exigir ventanas completas, QUALIFY para quedarse con el mínimo
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOQUE 1 · mart_capex_series: una fila por empresa y trimestre fiscal desde 2007
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_capex_series AS
WITH
co AS (                                                    -- empresas y mes de cierre fiscal
    SELECT DISTINCT ticker, fiscal_year_end_month AS fye
    FROM ref_company
),
spine AS (                                                 -- esqueleto: todos los cierres trimestrales posibles
    SELECT co.ticker, last_day(g.m)::DATE AS ddate         -- último día de cada mes...
    FROM co
    CROSS JOIN generate_series(TIMESTAMP '2005-01-01', TIMESTAMP '2026-12-01',
                               INTERVAL 1 MONTH) AS g(m)    -- ...un mes por fila
    WHERE month(g.m) % 3 = co.fye % 3                       -- ...pero solo los meses de cierre de trimestre
),                                                          -- (NVIDIA: ene/abr/jul/oct; el resto: mar/jun/sep/dic)
quarterly AS (                                             -- capex trimestral (Q04)
    SELECT ticker, ddate, value AS capex
    FROM core_fact_fq WHERE concept = 'capex'
),
dep AS (                                                   -- amortización trimestral publicada (Q04)
    SELECT ticker, ddate, value AS dep
    FROM core_fact_fq WHERE concept = 'depreciation_amortization'
),
annual AS (                                                -- capex anual / 12 meses
    SELECT ticker, ddate AS fy_end, value
    FROM core_fact_annual WHERE concept = 'capex'
),
filled AS (
    SELECT
        s.ticker,
        s.ddate,
        q.capex                                     AS capex_reported,
        COALESCE(q.capex, a.value / 4)              AS capex,          -- trimestral si existe; si no, anual / 4
        CASE WHEN q.capex IS NOT NULL THEN 'quarterly'
             WHEN a.value IS NOT NULL THEN 'annual/4' END AS capex_source,
        d.dep                                       AS dep_reported
    FROM spine AS s
    LEFT JOIN quarterly AS q ON q.ticker = s.ticker AND q.ddate = s.ddate
    LEFT JOIN dep       AS d ON d.ticker = s.ticker AND d.ddate = s.ddate
    LEFT JOIN annual    AS a                            -- el año (12 meses) que contiene este trimestre:
      ON a.ticker = s.ticker
     AND a.fy_end >= s.ddate                           -- termina en o después del trimestre...
     AND a.fy_end <  s.ddate + INTERVAL 12 MONTH       -- ...y antes de un año más tarde
    QUALIFY ROW_NUMBER() OVER (PARTITION BY s.ticker, s.ddate
                               ORDER BY a.fy_end NULLS LAST) = 1   -- si hay varios, el más cercano
),
last_q AS (                                                -- último trimestre con dato real por empresa
    SELECT ticker, MAX(ddate) AS last_ddate
    FROM filled WHERE capex_reported IS NOT NULL
    GROUP BY ticker
)
SELECT
    f.ticker,
    f.ddate                                                         AS period_end,
    date_trunc('quarter', f.ddate - INTERVAL 45 DAY)::DATE          AS cal_q,   -- misma regla que Q05
    year(f.ddate - INTERVAL 45 DAY) * 4
      + quarter(f.ddate - INTERVAL 45 DAY) - 1                      AS q_idx,
    f.capex,
    f.capex_source,
    f.dep_reported
FROM filled AS f
JOIN last_q AS l USING (ticker)
WHERE f.ddate <= l.last_ddate                                      -- nada del futuro
  AND f.capex IS NOT NULL                                          -- quita el principio sin datos
ORDER BY f.ticker, f.ddate;


-- -------------------------------------------------------------------------------------
-- BLOQUE 2 · mart_dep_fit: error del modelo para cada combinación de parámetros
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_fit AS
WITH
grid AS (                                                  -- rejilla de parámetros a probar
    SELECT l.lag_q, n.life_q
    FROM range(0, 13) AS l(lag_q)                          -- retraso D: 0..12 trimestres (hasta 3 años de obra)
    CROSS JOIN range(12, 62, 2) AS n(life_q)               -- vida L: 12..60 trimestres (3..15 años, de medio en medio)
    WHERE l.lag_q + n.life_q <= 56                         -- la historia desde 2007 no da para más
),
model AS (                                                 -- amortización modelo para cada trimestre y combinación
    SELECT
        t.ticker,
        t.q_idx,
        g.lag_q,
        g.life_q,
        t.dep_reported,
        SUM(c.capex) / g.life_q        AS dep_model        -- suma de las cohortes vivas / vida útil
    FROM mart_capex_series AS t                            -- t = trimestre que queremos explicar
    CROSS JOIN grid AS g                                   -- se repite para cada combinación
    JOIN mart_capex_series AS c                            -- c = trimestres de inversión que amortizan en t
      ON c.ticker = t.ticker
     AND c.q_idx BETWEEN t.q_idx - g.lag_q - g.life_q      -- ventana de L trimestres...
                     AND t.q_idx - g.lag_q - 1             -- ...que acaba D trimestres antes de t
    WHERE t.cal_q >= DATE '2021-01-01'                     -- periodo de calibración
      AND t.dep_reported IS NOT NULL
    GROUP BY t.ticker, t.q_idx, g.lag_q, g.life_q, t.dep_reported
    HAVING COUNT(c.capex) = g.life_q                       -- solo ventanas completas
)
SELECT
    ticker,
    lag_q,
    life_q,
    life_q / 4.0                                             AS life_years,
    COUNT(*)                                                 AS n_quarters,     -- trimestres usados en la calibración
    AVG(ABS(dep_model - dep_reported) / dep_reported)        AS mape,           -- error porcentual medio absoluto
    SUM(dep_model - dep_reported) / SUM(dep_reported)        AS bias            -- > 0: el modelo sobreestima
FROM model
GROUP BY ticker, lag_q, life_q
HAVING COUNT(*) >= 20                                        -- al menos 5 años de comparación
ORDER BY ticker, mape;


-- -------------------------------------------------------------------------------------
-- BLOQUE 2b · mart_amzn_dep_fit_annual: Amazon calibrada con la amortización SOLO del inmovilizado
-- -------------------------------------------------------------------------------------
-- Por qué: la línea de amortización del estado de flujos de Amazon incluye también la de contenidos
-- de vídeo y música y la de activos por arrendamiento operativo. En 2025 era 65.800 M$, frente a
-- 41.900 M$ de amortización del inmovilizado según la nota de segmentos del 10-K. Calibrar contra
-- la cifra grande daba una vida implícita de 4 años, artificialmente corta. Aquí se calibra contra la
-- cifra correcta (anual, 2021-2025, data/ref/ref_amzn_segments.csv) sumando el modelo trimestral por año.
CREATE OR REPLACE TABLE mart_amzn_dep_fit_annual AS
WITH
grid AS (
    SELECT l.lag_q, n.life_q
    FROM range(0, 13) AS l(lag_q)
    CROSS JOIN range(12, 62, 2) AS n(life_q)
    WHERE l.lag_q + n.life_q <= 56
),
seg_dep AS (                                               -- amortización del inmovilizado: suma de segmentos
    SELECT year, SUM(value_musd) * 1e6 AS dep_ppe          -- millones -> dólares
    FROM ref_amzn_segments
    WHERE metric = 'depreciation_amortization'
    GROUP BY year
),
model_q AS (                                               -- modelo trimestral (misma fórmula que el bloque 2)
    SELECT
        year(t.cal_q)              AS yr,
        t.q_idx,
        g.lag_q,
        g.life_q,
        SUM(c.capex) / g.life_q    AS dep_model
    FROM mart_capex_series AS t
    CROSS JOIN grid AS g
    JOIN mart_capex_series AS c
      ON c.ticker = t.ticker
     AND c.q_idx BETWEEN t.q_idx - g.lag_q - g.life_q AND t.q_idx - g.lag_q - 1
    WHERE t.ticker = 'AMZN'
      AND t.cal_q >= DATE '2021-01-01' AND t.cal_q < DATE '2026-01-01'
    GROUP BY year(t.cal_q), t.q_idx, g.lag_q, g.life_q
    HAVING COUNT(c.capex) = g.life_q
),
model_y AS (                                               -- de trimestres a años
    SELECT yr, lag_q, life_q, SUM(dep_model) AS dep_model
    FROM model_q
    GROUP BY yr, lag_q, life_q
    HAVING COUNT(*) = 4                                    -- solo años completos
)
SELECT
    'AMZN'                                                AS ticker,
    m.lag_q,
    m.life_q,
    m.life_q / 4.0                                        AS life_years,
    COUNT(*)                                              AS n_quarters,   -- aquí son años (5); mismo nombre para poder unir
    AVG(ABS(m.dep_model - s.dep_ppe) / s.dep_ppe)         AS mape,
    SUM(m.dep_model - s.dep_ppe) / SUM(s.dep_ppe)         AS bias
FROM model_y AS m
JOIN seg_dep AS s ON s.year = m.yr
GROUP BY m.lag_q, m.life_q
HAVING COUNT(*) = 5                                        -- los 5 años 2021-2025
ORDER BY mape;


-- -------------------------------------------------------------------------------------
-- BLOQUE 3 · mart_implied_life: la mejor combinación por empresa (+ identificabilidad)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_implied_life AS
WITH
fit AS (                                                   -- Amazon con su calibración anual correcta
    SELECT *, 'quarterly, cash-flow D&A line' AS calibration_basis
    FROM mart_dep_fit WHERE ticker <> 'AMZN'
    UNION ALL
    SELECT *, 'annual 2021-2025, PP&E D&A from 10-K segment note' AS calibration_basis
    FROM mart_amzn_dep_fit_annual
),
best AS (
    SELECT *
    FROM fit
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY mape) = 1   -- la de menor error
),
near AS (                                                   -- combinaciones casi igual de buenas
    SELECT f.ticker,
           COUNT(*)            AS n_near_best,              -- cuántas a menos de 1 punto de error
           MIN(f.life_years)   AS near_best_min_life,       -- rango de vidas útiles que cubren
           MAX(f.life_years)   AS near_best_max_life,
           MIN(f.lag_q)        AS near_best_min_lag,
           MAX(f.lag_q)        AS near_best_max_lag
    FROM fit AS f
    JOIN best AS b ON b.ticker = f.ticker
    WHERE f.mape <= b.mape + 0.01
    GROUP BY f.ticker
)
SELECT b.*, n.n_near_best, n.near_best_min_life, n.near_best_max_life,
       n.near_best_min_lag, n.near_best_max_lag
FROM best AS b
JOIN near AS n USING (ticker)
ORDER BY ticker;


-- -------------------------------------------------------------------------------------
-- BLOQUE 4 · mart_dep_model: modelo vs publicado con los parámetros elegidos (para el gráfico)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_model AS
SELECT
    t.ticker,
    t.cal_q,
    t.q_idx,
    b.lag_q,
    b.life_q,
    t.dep_reported,
    SUM(c.capex) / b.life_q                      AS dep_model
FROM mart_capex_series AS t
JOIN mart_implied_life AS b ON b.ticker = t.ticker
JOIN mart_capex_series AS c
  ON c.ticker = t.ticker
 AND c.q_idx BETWEEN t.q_idx - b.lag_q - b.life_q AND t.q_idx - b.lag_q - 1
GROUP BY t.ticker, t.cal_q, t.q_idx, b.lag_q, b.life_q, t.dep_reported
HAVING COUNT(c.capex) = b.life_q
ORDER BY t.ticker, t.cal_q;

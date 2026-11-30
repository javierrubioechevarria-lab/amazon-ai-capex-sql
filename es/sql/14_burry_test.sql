-- =====================================================================================
-- 14_burry_test.sql  ·  Poner a prueba la tesis pública sobre la vida útil
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   En noviembre de 2025 Michael Burry sostuvo, en una publicación en X, que las grandes plataformas
--   inflan su beneficio alargando la vida útil de servidores y redes. Estimó unos 176.000 M$ de
--   amortización infravalorada en 2026-2028 para CINCO empresas (Amazon, Microsoft, Alphabet, Meta y
--   Oracle) y un beneficio inflado en 2028 de ~27 % en Oracle y ~21 % en Meta. OJO: no es "un 20 % del
--   beneficio conjunto", como repiten algunos medios. Fuente: prensa (Fortune, Business Insider); la
--   publicación original en X no se ha podido leer. Nuestro grupo NO incluye a Oracle.
--   Aquí se hace la pregunta con nuestros datos:
--     "Si estas empresas amortizaran su inversión en 4 años en vez de 6, ¿cuánta amortización más
--      tendrían en los próximos 12 trimestres y qué parte de su beneficio operativo sería?"
--   Además se lista lo que cada empresa DECLARÓ que movieron sus propios cambios de vida útil.
--
-- CÓMO LEERLO (importante para la entrevista)
--   El modelo aplica la vida útil a TODO el capex, incluidos terrenos y edificios, que en realidad
--   duran 25-40 años. Por eso es una COTA SUPERIOR: el efecto real, limitado a servidores y redes,
--   sería menor. Por eso el resultado se da como RANGO según qué parte del capex son servidores:
--     share_stock_2025 = 0,32   servidores y redes / inmovilizado bruto de Amazon a cierre de 2025
--                               (172.492 de 534.098 M$, 10-K 2025). Mide el STOCK: cota baja.
--     share_flow_2025  = 0,424  aumento bruto de servidores / aumento bruto total en 2025
--                               (59.336 de 140.043 M$). Mide la inversión NUEVA, que es más de IA.
--     all_capex        = 1,00   todo el capex a 4 años: cota alta extrema (no realista).
--   OJO: los pesos son de Amazon y se aplican a las cuatro empresas por falta de desglose
--   comparable en los datos de la SEC. Es un supuesto declarado, no un dato de cada empresa.
--   Se compara la misma empresa consigo misma (4 frente a 6 años), con 4 trimestres de retraso
--   de obra y capex constante al ritmo actual.
--
-- ENTRADA : mart_capex_series, mart_cash, ref_useful_life
-- SALIDA  : mart_burry_test       -> por empresa y en total
--           mart_declared_changes -> efectos declarados de los cambios de vida útil (todas las empresas)
-- TÉCNICAS: proyección por cohortes con dos vidas a la vez, agregación con FILTER,
--           GROUPING SETS para la fila total dentro de cada escenario de peso
-- =====================================================================================

CREATE OR REPLACE TABLE mart_burry_test AS
WITH
spenders AS (SELECT * FROM (VALUES ('AMZN'), ('GOOGL'), ('META'), ('MSFT')) AS v(ticker)),
lives AS (SELECT * FROM (VALUES (16, 'life_4y'), (24, 'life_6y')) AS v(life_q, life_case)),
server_share AS (                                                  -- qué parte del capex es "servidores"
    SELECT * FROM (VALUES (0.32,  'share_stock_2025', 1),
                          (0.424, 'share_flow_2025',  2),
                          (1.00,  'all_capex',        3)) AS v(share, share_case, share_order)
),
last AS (
    SELECT ticker, MAX(q_idx) AS last_idx FROM mart_capex_series
    WHERE ticker IN (SELECT ticker FROM spenders) GROUP BY ticker
),
run_rate AS (                                                      -- capex medio de los últimos 4 trimestres
    SELECT s.ticker, AVG(s.capex) AS capex_q
    FROM mart_capex_series AS s JOIN last AS l USING (ticker)
    WHERE s.q_idx > l.last_idx - 4
    GROUP BY s.ticker
),
series AS (                                                        -- histórico + 12 trimestres a ritmo constante
    SELECT s.ticker, s.q_idx, s.capex
    FROM mart_capex_series AS s WHERE s.ticker IN (SELECT ticker FROM spenders)
    UNION ALL
    SELECT l.ticker, l.last_idx + h.h, r.capex_q
    FROM last AS l JOIN run_rate AS r USING (ticker) CROSS JOIN range(1, 13) AS h(h)
),
proj AS (                                                          -- amortización de los próximos 12 trimestres
    SELECT l.ticker, v.life_case, h.h AS horizon,
           SUM(s.capex) / v.life_q AS dep_model
    FROM last AS l
    CROSS JOIN lives AS v
    CROSS JOIN range(1, 13) AS h(h)
    JOIN series AS s
      ON s.ticker = l.ticker
     AND s.q_idx BETWEEN l.last_idx + h.h - 4 - v.life_q AND l.last_idx + h.h - 4 - 1   -- 4 trimestres de obra
    GROUP BY l.ticker, v.life_case, v.life_q, h.h
    HAVING COUNT(s.capex) = v.life_q
),
latest AS (                                                        -- beneficio operativo de los últimos 12 meses
    SELECT ticker, operating_income_ttm
    FROM mart_cash
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY q_idx DESC) = 1
),
by_company AS (
    SELECT
        p.ticker,
        SUM(p.dep_model) FILTER (WHERE p.life_case = 'life_4y')    AS dep_12q_if_4y,
        SUM(p.dep_model) FILTER (WHERE p.life_case = 'life_6y')    AS dep_12q_if_6y,
        MAX(c.operating_income_ttm) * 3                             AS opinc_3y_flat            -- beneficio constante 3 años
    FROM proj AS p
    JOIN latest AS c ON c.ticker = p.ticker
    GROUP BY p.ticker
)
SELECT
    w.share_case,
    MAX(w.share)                                                    AS server_share,
    COALESCE(b.ticker, 'TOTAL 4')                                   AS ticker,   -- la fila sin empresa = total
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y) * MAX(w.share)          AS extra_dep_12q,
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y) * MAX(w.share)
        / SUM(b.opinc_3y_flat)                                      AS pct_opinc_3y,
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y)                          AS extra_dep_all_capex   -- referencia
FROM by_company AS b
CROSS JOIN server_share AS w                                        -- cada empresa x cada peso
GROUP BY GROUPING SETS ((w.share_case, b.ticker), (w.share_case))   -- detalle + total por peso
ORDER BY MAX(w.share_order), ticker;


CREATE OR REPLACE TABLE mart_declared_changes AS
SELECT
    ticker,
    CAST(effective_date AS DATE)                    AS effective_date,
    asset_class,
    old_life_years::VARCHAR                         AS old_life_years,
    new_life_years::VARCHAR                         AS new_life_years,
    -stated_depreciation_change_usd / 1e6           AS profit_effect_musd,     -- + = sube el beneficio
    verified_in_10k,                                -- 'yes' = leído en el 10-K; 'no' = solo prensa
    impact_note,
    source_url
FROM ref_useful_life
ORDER BY ticker, effective_date;

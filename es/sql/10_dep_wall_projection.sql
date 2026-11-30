-- =====================================================================================
-- 10_dep_wall_projection.sql  ·  H2c: el muro de amortización
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   La pregunta clave del proyecto: ¿cuánta amortización llega en los próximos 2 años por
--   lo que YA se ha invertido, aunque dejaran de invertir hoy? Y: ¿cuánto beneficio depende
--   de la vida útil que elige la empresa?
--
--   Con el modelo de Q09 se proyectan 8 trimestres en dos escenarios:
--     stop_today    -> capex futuro = 0: el suelo de amortización ya comprometido
--     flat_run_rate -> capex futuro = media de los últimos 4 trimestres
--   y seis supuestos (sensibilidad):
--     implied, implied_minus_1y, implied_plus_1y (la de Q09 ± 1 año), fixed_4y, fixed_6y y
--     common_lag1y_6y: 1 año de obra y 6 de vida para TODAS. Quita el ruido de la calibración
--     de cada empresa: si el ranking cambia con este supuesto, depende de la calibración.
--
-- MÉTRICAS
--   B5 dep_year2_model           amortización de los trimestres +5..+8 (el "año 2")
--   B6 wall_pct_operating_income (amortización año 2 - últimos 4 trimestres) / beneficio operativo TTM
--      wall_pct_revenue          lo mismo en puntos de margen sobre ingresos
--   B7 life_choice_pct_opinc     amortización con 4 años - con 6 años (últimos 4 trimestres)
--                                / beneficio operativo: cuánto beneficio es una elección contable
--   Las comparaciones son siempre modelo contra modelo, para que el sesgo del modelo se cancele.
--
-- ENTRADA : mart_capex_series, mart_implied_life, mart_cash
-- SALIDA  : mart_dep_projection, mart_dep_wall, mart_life_choice
-- TÉCNICAS: VALUES como tabla, range() para el horizonte, UNION ALL de histórico y futuro,
--           escenarios por CROSS JOIN, agregación condicional, aritmética con índice de trimestre
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOQUE 1 · mart_dep_projection: amortización modelo de -3 a +8 trimestres
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_projection AS
WITH
best AS (SELECT ticker, lag_q, life_q FROM mart_implied_life),      -- parámetros de Q09
lives AS (                                                          -- supuestos de vida útil
    SELECT ticker, lag_q, life_q,     'implied'          AS life_case FROM best
    UNION ALL SELECT ticker, lag_q, life_q - 4, 'implied_minus_1y'   FROM best   -- 4 trimestres = 1 año
    UNION ALL SELECT ticker, lag_q, life_q + 4, 'implied_plus_1y'    FROM best
    UNION ALL SELECT ticker, lag_q, 16,         'fixed_4y'           FROM best   -- política "antigua"
    UNION ALL SELECT ticker, lag_q, 24,         'fixed_6y'           FROM best   -- política "nueva"
    UNION ALL SELECT ticker, 4,     24,         'common_lag1y_6y'    FROM best   -- mismo supuesto para todas:
),                                                                  -- 1 año de obra y 6 de vida (robustez)
last AS (                                                           -- último trimestre real por empresa
    SELECT ticker, MAX(q_idx) AS last_idx
    FROM mart_capex_series GROUP BY ticker
),
run_rate AS (                                                       -- capex medio de los últimos 4 trimestres
    SELECT s.ticker, AVG(s.capex) AS capex_last4
    FROM mart_capex_series AS s
    JOIN last AS l USING (ticker)
    WHERE s.q_idx > l.last_idx - 4
    GROUP BY s.ticker
),
scenarios AS (                                                      -- tabla de escenarios escrita a mano
    SELECT * FROM (VALUES ('stop_today'), ('flat_run_rate')) AS v(scenario)
),
future AS (                                                         -- capex de los 8 trimestres futuros
    SELECT
        l.ticker,
        sc.scenario,
        l.last_idx + h.h                                   AS q_idx,
        CASE sc.scenario WHEN 'stop_today' THEN 0
                         ELSE r.capex_last4 END            AS capex
    FROM last AS l
    CROSS JOIN scenarios AS sc
    CROSS JOIN range(1, 9) AS h(h)                                  -- h = 1..8 trimestres adelante
    JOIN run_rate AS r USING (ticker)
),
series AS (                                                         -- histórico + futuro, por escenario
    SELECT s.ticker, sc.scenario, s.q_idx, s.capex
    FROM mart_capex_series AS s
    CROSS JOIN scenarios AS sc                                      -- el histórico es igual en los dos
    UNION ALL
    SELECT ticker, scenario, q_idx, capex FROM future
),
targets AS (                                                        -- trimestres a calcular: -3..+8
    SELECT l.ticker, l.last_idx + h.h AS q_idx, h.h AS horizon
    FROM last AS l
    CROSS JOIN range(-3, 9) AS h(h)
)
SELECT
    t.ticker,
    sc.scenario,
    v.life_case,
    v.lag_q,
    v.life_q,
    t.horizon,                                                      -- 0 = último trimestre real
    t.q_idx,
    make_date(CAST(t.q_idx // 4 AS INTEGER),                        -- de índice a fecha: año...
              CAST((t.q_idx % 4) * 3 + 1 AS INTEGER), 1) AS cal_q,  -- ...y primer mes del trimestre
    SUM(s.capex) / v.life_q                                AS dep_model
FROM targets AS t
CROSS JOIN scenarios AS sc
JOIN lives AS v ON v.ticker = t.ticker
JOIN series AS s
  ON s.ticker   = t.ticker
 AND s.scenario = sc.scenario
 AND s.q_idx BETWEEN t.q_idx - v.lag_q - v.life_q AND t.q_idx - v.lag_q - 1   -- misma ventana que Q09
GROUP BY t.ticker, sc.scenario, v.life_case, v.lag_q, v.life_q, t.horizon, t.q_idx
HAVING COUNT(s.capex) = v.life_q                                    -- solo ventanas completas
ORDER BY t.ticker, sc.scenario, v.life_case, t.horizon;


-- -------------------------------------------------------------------------------------
-- BLOQUE 2 · mart_dep_wall: el muro en una fila por empresa, escenario y vida útil
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_wall AS
WITH
agg AS (
    SELECT
        ticker, scenario, life_case, lag_q, life_q,
        SUM(dep_model) FILTER (WHERE horizon BETWEEN -3 AND 0) AS dep_last4_model,  -- últimos 12 meses (modelo)
        SUM(dep_model) FILTER (WHERE horizon BETWEEN  1 AND 4) AS dep_next4_model,  -- año 1
        SUM(dep_model) FILTER (WHERE horizon BETWEEN  5 AND 8) AS dep_year2_model,  -- año 2 (B5)
        COUNT(*)                                               AS n_quarters
    FROM mart_dep_projection
    GROUP BY ticker, scenario, life_case, lag_q, life_q
),
latest AS (                                                          -- última foto TTM de cada empresa
    SELECT ticker, cal_q, revenue_ttm, operating_income_ttm, dep_ttm
    FROM mart_cash
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY q_idx DESC) = 1
)
SELECT
    a.*,
    l.cal_q                                                        AS last_cal_q,
    l.dep_ttm                                                      AS dep_ttm_reported,
    l.operating_income_ttm,
    l.revenue_ttm,
    a.dep_year2_model / NULLIF(a.dep_last4_model, 0) - 1           AS dep_growth_year2,
    (a.dep_year2_model - a.dep_last4_model)
        / NULLIF(l.operating_income_ttm, 0)                        AS wall_pct_operating_income,  -- B6
    (a.dep_year2_model - a.dep_last4_model)
        / NULLIF(l.revenue_ttm, 0)                                 AS wall_pct_revenue           -- puntos de margen
FROM agg AS a
JOIN latest AS l USING (ticker)
WHERE a.n_quarters = 12                                            -- proyección completa
ORDER BY a.ticker, a.scenario, a.life_case;


-- -------------------------------------------------------------------------------------
-- BLOQUE 3 · mart_life_choice: cuánto beneficio depende de la vida útil (B7)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_life_choice AS
SELECT
    ticker,
    MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_4y')     AS dep_last4_if_4y,
    MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_6y')     AS dep_last4_if_6y,
    MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_4y')
      - MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_6y') AS extra_dep_4y_vs_6y,
    (MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_4y')
      - MAX(dep_last4_model) FILTER (WHERE life_case = 'fixed_6y'))
      / NULLIF(MAX(operating_income_ttm), 0)                       AS life_choice_pct_opinc   -- B7
FROM mart_dep_wall
WHERE scenario = 'stop_today'                                      -- el pasado es igual en los dos escenarios
GROUP BY ticker
ORDER BY ticker;

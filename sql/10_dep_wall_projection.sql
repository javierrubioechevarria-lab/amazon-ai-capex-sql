-- =====================================================================================
-- 10_dep_wall_projection.sql  ·  H2c: the depreciation wall
-- =====================================================================================
-- WHAT THIS STEP DOES
--   The project's key question: how much depreciation arrives in the next 2 years from
--   what has ALREADY been invested, even if they stopped investing today? And: how much profit depends
--   on the useful life the company chooses?
--
--   With the Q09 model, 8 quarters are projected under two scenarios:
--     stop_today    -> future capex = 0: the depreciation floor already committed
--     flat_run_rate -> future capex = average of the last 4 quarters
--   and six assumptions (sensitivity):
--     implied, implied_minus_1y, implied_plus_1y (the Q09 one ± 1 year), fixed_4y, fixed_6y and
--     common_lag1y_6y: 1 year of construction and 6 of life for ALL. It removes the noise of each
--     company's calibration: if the ranking changes under this assumption, it depends on the calibration.
--
-- METRICS
--   B5 dep_year2_model           depreciation in quarters +5..+8 ("year 2")
--   B6 wall_pct_operating_income (year-2 depreciation - last 4 quarters) / TTM operating income
--      wall_pct_revenue          the same in margin points over revenue
--   B7 life_choice_pct_opinc     depreciation with 4 years - with 6 years (last 4 quarters)
--                                / operating income: how much profit is an accounting choice
--   Comparisons are always model against model, so the model's bias cancels out.
--
-- INPUT   : mart_capex_series, mart_implied_life, mart_cash
-- OUTPUT  : mart_dep_projection, mart_dep_wall, mart_life_choice
-- TECHNIQUES: VALUES as a table, range() for the horizon, UNION ALL of history and future,
--           scenarios via CROSS JOIN, conditional aggregation, arithmetic on a quarter index
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOCK 1 · mart_dep_projection: model depreciation from -3 to +8 quarters
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_projection AS
WITH
best AS (SELECT ticker, lag_q, life_q FROM mart_implied_life),      -- parameters from Q09
lives AS (                                                          -- useful-life assumptions
    SELECT ticker, lag_q, life_q,     'implied'          AS life_case FROM best
    UNION ALL SELECT ticker, lag_q, life_q - 4, 'implied_minus_1y'   FROM best   -- 4 quarters = 1 year
    UNION ALL SELECT ticker, lag_q, life_q + 4, 'implied_plus_1y'    FROM best
    UNION ALL SELECT ticker, lag_q, 16,         'fixed_4y'           FROM best   -- "old" policy
    UNION ALL SELECT ticker, lag_q, 24,         'fixed_6y'           FROM best   -- "new" policy
    UNION ALL SELECT ticker, 4,     24,         'common_lag1y_6y'    FROM best   -- same assumption for all:
),                                                                  -- 1 year of construction and 6 of life (robustness)
last AS (                                                           -- last actual quarter per company
    SELECT ticker, MAX(q_idx) AS last_idx
    FROM mart_capex_series GROUP BY ticker
),
run_rate AS (                                                       -- average capex of the last 4 quarters
    SELECT s.ticker, AVG(s.capex) AS capex_last4
    FROM mart_capex_series AS s
    JOIN last AS l USING (ticker)
    WHERE s.q_idx > l.last_idx - 4
    GROUP BY s.ticker
),
scenarios AS (                                                      -- scenario table written by hand
    SELECT * FROM (VALUES ('stop_today'), ('flat_run_rate')) AS v(scenario)
),
future AS (                                                         -- capex for the 8 future quarters
    SELECT
        l.ticker,
        sc.scenario,
        l.last_idx + h.h                                   AS q_idx,
        CASE sc.scenario WHEN 'stop_today' THEN 0
                         ELSE r.capex_last4 END            AS capex
    FROM last AS l
    CROSS JOIN scenarios AS sc
    CROSS JOIN range(1, 9) AS h(h)                                  -- h = 1..8 quarters ahead
    JOIN run_rate AS r USING (ticker)
),
series AS (                                                         -- history + future, by scenario
    SELECT s.ticker, sc.scenario, s.q_idx, s.capex
    FROM mart_capex_series AS s
    CROSS JOIN scenarios AS sc                                      -- history is the same in both
    UNION ALL
    SELECT ticker, scenario, q_idx, capex FROM future
),
targets AS (                                                        -- quarters to compute: -3..+8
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
    t.horizon,                                                      -- 0 = last actual quarter
    t.q_idx,
    make_date(CAST(t.q_idx // 4 AS INTEGER),                        -- from index to date: year...
              CAST((t.q_idx % 4) * 3 + 1 AS INTEGER), 1) AS cal_q,  -- ...and first month of the quarter
    SUM(s.capex) / v.life_q                                AS dep_model
FROM targets AS t
CROSS JOIN scenarios AS sc
JOIN lives AS v ON v.ticker = t.ticker
JOIN series AS s
  ON s.ticker   = t.ticker
 AND s.scenario = sc.scenario
 AND s.q_idx BETWEEN t.q_idx - v.lag_q - v.life_q AND t.q_idx - v.lag_q - 1   -- same window as Q09
GROUP BY t.ticker, sc.scenario, v.life_case, v.lag_q, v.life_q, t.horizon, t.q_idx
HAVING COUNT(s.capex) = v.life_q                                    -- complete windows only
ORDER BY t.ticker, sc.scenario, v.life_case, t.horizon;


-- -------------------------------------------------------------------------------------
-- BLOCK 2 · mart_dep_wall: the wall in one row per company, scenario and useful life
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_wall AS
WITH
agg AS (
    SELECT
        ticker, scenario, life_case, lag_q, life_q,
        SUM(dep_model) FILTER (WHERE horizon BETWEEN -3 AND 0) AS dep_last4_model,  -- last 12 months (model)
        SUM(dep_model) FILTER (WHERE horizon BETWEEN  1 AND 4) AS dep_next4_model,  -- year 1
        SUM(dep_model) FILTER (WHERE horizon BETWEEN  5 AND 8) AS dep_year2_model,  -- year 2 (B5)
        COUNT(*)                                               AS n_quarters
    FROM mart_dep_projection
    GROUP BY ticker, scenario, life_case, lag_q, life_q
),
latest AS (                                                          -- latest TTM snapshot for each company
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
        / NULLIF(l.revenue_ttm, 0)                                 AS wall_pct_revenue           -- margin points
FROM agg AS a
JOIN latest AS l USING (ticker)
WHERE a.n_quarters = 12                                            -- full projection
ORDER BY a.ticker, a.scenario, a.life_case;


-- -------------------------------------------------------------------------------------
-- BLOCK 3 · mart_life_choice: how much profit depends on the useful life (B7)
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
WHERE scenario = 'stop_today'                                      -- the past is the same in both scenarios
GROUP BY ticker
ORDER BY ticker;

-- =====================================================================================
-- 09_dep_cohort_model.sql  ·  H2b: which useful life explains the reported depreciation?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   The heart of the project. Depreciation is rebuilt from capex with a
--   COHORT model: what is invested each quarter is depreciated in equal parts over
--   L quarters, starting after a construction lag D (a data center is not
--   depreciated until it is placed in service):
--
--       model_depreciation(t) = SUM of capex(t-D-L) ... capex(t-D-1), divided by L
--
--   Every combination of D (0 to 12 quarters) and L (3 to 15 years) is tried and the one
--   that best reproduces reported depreciation since 2021 is chosen (lowest mean absolute
--   percentage error). That L is the "implied useful life": a blended average of land, buildings and
--   servers, NOT the life of a server. It is used to compare companies and to project (Q10).
--
-- AVAILABLE HISTORY
--   The SEC zips start in 2009 (XBRL mandatory from mid-2009) and every 10-K carries
--   3 years of flows: there is ANNUAL capex from 2007. Where there is no quarter, annual / 4 is used (declared
--   assumption). With history from 2007 and calibration from 2021, lag + life <= 56 quarters.
--
-- IDENTIFIABILITY (interview question: "how reliable is your implied life?")
--   If many different combinations give almost the same error, the data cannot tell
--   them apart. mart_implied_life stores how many combinations are within 1 point of the best
--   error and the range of useful lives they cover. Narrow range = well-identified parameter.
--
-- INPUT   : core_fact_fq, core_fact_annual, ref_company
-- OUTPUT  : mart_capex_series -> quarterly capex series (and reported depreciation) since 2007
--           mart_dep_fit      -> model error for each (lag, useful life) combination
--           mart_amzn_dep_fit_annual -> Amazon calibrated against depreciation of property and equipment (10-K)
--           mart_implied_life -> best combination per company (+ identifiability)
--           mart_dep_model    -> model vs reported depreciation, quarter by quarter
-- TECHNIQUES: generate_series and range as tables, CROSS JOIN for the parameter grid,
--           self-join with a variable-length window (does not fit a fixed ROWS BETWEEN),
--           HAVING to require complete windows, QUALIFY to keep the minimum
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOCK 1 · mart_capex_series: one row per company and fiscal quarter since 2007
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_capex_series AS
WITH
co AS (                                                    -- companies and fiscal year-end month
    SELECT DISTINCT ticker, fiscal_year_end_month AS fye
    FROM ref_company
),
spine AS (                                                 -- skeleton: every possible quarter end
    SELECT co.ticker, last_day(g.m)::DATE AS ddate         -- last day of each month...
    FROM co
    CROSS JOIN generate_series(TIMESTAMP '2005-01-01', TIMESTAMP '2026-12-01',
                               INTERVAL 1 MONTH) AS g(m)    -- ...one month per row
    WHERE month(g.m) % 3 = co.fye % 3                       -- ...but only quarter-end months
),                                                          -- (NVIDIA: Jan/Apr/Jul/Oct; the rest: Mar/Jun/Sep/Dec)
quarterly AS (                                             -- quarterly capex (Q04)
    SELECT ticker, ddate, value AS capex
    FROM core_fact_fq WHERE concept = 'capex'
),
dep AS (                                                   -- reported quarterly depreciation (Q04)
    SELECT ticker, ddate, value AS dep
    FROM core_fact_fq WHERE concept = 'depreciation_amortization'
),
annual AS (                                                -- annual / 12-month capex
    SELECT ticker, ddate AS fy_end, value
    FROM core_fact_annual WHERE concept = 'capex'
),
filled AS (
    SELECT
        s.ticker,
        s.ddate,
        q.capex                                     AS capex_reported,
        COALESCE(q.capex, a.value / 4)              AS capex,          -- quarterly if it exists; otherwise annual / 4
        CASE WHEN q.capex IS NOT NULL THEN 'quarterly'
             WHEN a.value IS NOT NULL THEN 'annual/4' END AS capex_source,
        d.dep                                       AS dep_reported
    FROM spine AS s
    LEFT JOIN quarterly AS q ON q.ticker = s.ticker AND q.ddate = s.ddate
    LEFT JOIN dep       AS d ON d.ticker = s.ticker AND d.ddate = s.ddate
    LEFT JOIN annual    AS a                            -- the year (12 months) that contains this quarter:
      ON a.ticker = s.ticker
     AND a.fy_end >= s.ddate                           -- ends on or after the quarter...
     AND a.fy_end <  s.ddate + INTERVAL 12 MONTH       -- ...and before one year later
    QUALIFY ROW_NUMBER() OVER (PARTITION BY s.ticker, s.ddate
                               ORDER BY a.fy_end NULLS LAST) = 1   -- if there are several, the closest one
),
last_q AS (                                                -- last quarter with actual data per company
    SELECT ticker, MAX(ddate) AS last_ddate
    FROM filled WHERE capex_reported IS NOT NULL
    GROUP BY ticker
)
SELECT
    f.ticker,
    f.ddate                                                         AS period_end,
    date_trunc('quarter', f.ddate - INTERVAL 45 DAY)::DATE          AS cal_q,   -- same rule as Q05
    year(f.ddate - INTERVAL 45 DAY) * 4
      + quarter(f.ddate - INTERVAL 45 DAY) - 1                      AS q_idx,
    f.capex,
    f.capex_source,
    f.dep_reported
FROM filled AS f
JOIN last_q AS l USING (ticker)
WHERE f.ddate <= l.last_ddate                                      -- nothing from the future
  AND f.capex IS NOT NULL                                          -- drop the start with no data
ORDER BY f.ticker, f.ddate;


-- -------------------------------------------------------------------------------------
-- BLOCK 2 · mart_dep_fit: model error for each parameter combination
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_dep_fit AS
WITH
grid AS (                                                  -- parameter grid to test
    SELECT l.lag_q, n.life_q
    FROM range(0, 13) AS l(lag_q)                          -- lag D: 0..12 quarters (up to 3 years of construction)
    CROSS JOIN range(12, 62, 2) AS n(life_q)               -- life L: 12..60 quarters (3..15 years, in half-year steps)
    WHERE l.lag_q + n.life_q <= 56                         -- history from 2007 does not allow more
),
model AS (                                                 -- model depreciation for each quarter and combination
    SELECT
        t.ticker,
        t.q_idx,
        g.lag_q,
        g.life_q,
        t.dep_reported,
        SUM(c.capex) / g.life_q        AS dep_model        -- sum of live cohorts / useful life
    FROM mart_capex_series AS t                            -- t = quarter we want to explain
    CROSS JOIN grid AS g                                   -- repeated for each combination
    JOIN mart_capex_series AS c                            -- c = investment quarters that depreciate in t
      ON c.ticker = t.ticker
     AND c.q_idx BETWEEN t.q_idx - g.lag_q - g.life_q      -- window of L quarters...
                     AND t.q_idx - g.lag_q - 1             -- ...ending D quarters before t
    WHERE t.cal_q >= DATE '2021-01-01'                     -- calibration period
      AND t.dep_reported IS NOT NULL
    GROUP BY t.ticker, t.q_idx, g.lag_q, g.life_q, t.dep_reported
    HAVING COUNT(c.capex) = g.life_q                       -- complete windows only
)
SELECT
    ticker,
    lag_q,
    life_q,
    life_q / 4.0                                             AS life_years,
    COUNT(*)                                                 AS n_quarters,     -- quarters used in the calibration
    AVG(ABS(dep_model - dep_reported) / dep_reported)        AS mape,           -- mean absolute percentage error
    SUM(dep_model - dep_reported) / SUM(dep_reported)        AS bias            -- > 0: the model overestimates
FROM model
GROUP BY ticker, lag_q, life_q
HAVING COUNT(*) >= 20                                        -- at least 5 years of comparison
ORDER BY ticker, mape;


-- -------------------------------------------------------------------------------------
-- BLOCK 2b · mart_amzn_dep_fit_annual: Amazon calibrated with depreciation of property and equipment ONLY
-- -------------------------------------------------------------------------------------
-- Why: the depreciation line in Amazon's cash flow statement also includes video and music
-- content amortization and operating-lease asset amortization. In 2025 it was 65,800 M$, against
-- 41,900 M$ of depreciation of property and equipment per the 10-K segment note. Calibrating against
-- the big figure gave an implied life of 4 years, artificially short. Here the calibration uses the
-- correct figure (annual, 2021-2025, data/ref/ref_amzn_segments.csv), summing the quarterly model by year.
CREATE OR REPLACE TABLE mart_amzn_dep_fit_annual AS
WITH
grid AS (
    SELECT l.lag_q, n.life_q
    FROM range(0, 13) AS l(lag_q)
    CROSS JOIN range(12, 62, 2) AS n(life_q)
    WHERE l.lag_q + n.life_q <= 56
),
seg_dep AS (                                               -- depreciation of property and equipment: sum of segments
    SELECT year, SUM(value_musd) * 1e6 AS dep_ppe          -- millions -> dollars
    FROM ref_amzn_segments
    WHERE metric = 'depreciation_amortization'
    GROUP BY year
),
model_q AS (                                               -- quarterly model (same formula as block 2)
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
model_y AS (                                               -- from quarters to years
    SELECT yr, lag_q, life_q, SUM(dep_model) AS dep_model
    FROM model_q
    GROUP BY yr, lag_q, life_q
    HAVING COUNT(*) = 4                                    -- complete years only
)
SELECT
    'AMZN'                                                AS ticker,
    m.lag_q,
    m.life_q,
    m.life_q / 4.0                                        AS life_years,
    COUNT(*)                                              AS n_quarters,   -- years here (5); same name so it can be unioned
    AVG(ABS(m.dep_model - s.dep_ppe) / s.dep_ppe)         AS mape,
    SUM(m.dep_model - s.dep_ppe) / SUM(s.dep_ppe)         AS bias
FROM model_y AS m
JOIN seg_dep AS s ON s.year = m.yr
GROUP BY m.lag_q, m.life_q
HAVING COUNT(*) = 5                                        -- the 5 years 2021-2025
ORDER BY mape;


-- -------------------------------------------------------------------------------------
-- BLOCK 3 · mart_implied_life: the best combination per company (+ identifiability)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_implied_life AS
WITH
fit AS (                                                   -- Amazon with its correct annual calibration
    SELECT *, 'quarterly, cash-flow D&A line' AS calibration_basis
    FROM mart_dep_fit WHERE ticker <> 'AMZN'
    UNION ALL
    SELECT *, 'annual 2021-2025, PP&E D&A from 10-K segment note' AS calibration_basis
    FROM mart_amzn_dep_fit_annual
),
best AS (
    SELECT *
    FROM fit
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY mape) = 1   -- the one with the lowest error
),
near AS (                                                   -- almost equally good combinations
    SELECT f.ticker,
           COUNT(*)            AS n_near_best,              -- how many within 1 point of error
           MIN(f.life_years)   AS near_best_min_life,       -- range of useful lives they cover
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
-- BLOCK 4 · mart_dep_model: model vs reported with the chosen parameters (for the chart)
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

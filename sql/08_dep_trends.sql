-- =====================================================================================
-- 08_dep_trends.sql  ·  H2a: is depreciation growing faster than revenue?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   First test of the project's core. Today's capex becomes depreciation
--   over the coming years. If depreciation grows faster than revenue, the
--   operating margin narrows even while the business grows.
--
-- METRICS
--   B1 dep_to_capex        depreciation / capex (TTM). < 1 = the asset base is growing and
--                          future depreciation will rise. The lower it is, the bigger the "pending bill".
--   B2 dep_yoy, revenue_yoy and their difference (dep_minus_revenue_growth)
--      dep_to_revenue      depreciation / revenue: how much of each sales dollar goes to depreciation
--   Policy-change marker: the quarter in which the company changed the useful life of its
--   servers (data/ref/ref_useful_life.csv). If depreciation slows right after the useful life
--   is extended, that is the first evidence that profit depends on an accounting choice.
--
-- INPUT   : mart_cash, ref_useful_life
-- OUTPUT  : mart_dep_trends
-- TECHNIQUES: self-join for year-on-year, LEFT JOIN on a date range, STRING_AGG
-- =====================================================================================

CREATE OR REPLACE TABLE mart_dep_trends AS
WITH base AS (
    SELECT
        c.ticker,
        c.cal_q,
        c.q_idx,
        c.dep_ttm,
        c.capex_ttm,
        c.revenue_ttm,
        c.operating_income_ttm,
        c.revenue_yoy,
        c.dep_ttm / NULLIF(c.capex_ttm, 0)                          AS dep_to_capex,     -- B1
        c.dep_ttm / NULLIF(c.revenue_ttm, 0)                        AS dep_to_revenue,
        c.operating_income_ttm / NULLIF(c.revenue_ttm, 0)           AS operating_margin,
        c.dep_ttm / NULLIF(p.dep_ttm, 0) - 1                        AS dep_yoy           -- B2
    FROM mart_cash AS c
    LEFT JOIN mart_cash AS p                                         -- the same quarter one year earlier
      ON p.ticker = c.ticker
     AND p.q_idx  = c.q_idx - 4
),
policy AS (                                                         -- useful-life changes by calendar quarter
    SELECT
        b.ticker,
        b.cal_q,
        STRING_AGG(u.asset_class::VARCHAR || ': ' || u.old_life_years::VARCHAR || ' -> ' || u.new_life_years::VARCHAR || ' years',
                   '; ')                                             AS useful_life_change
    FROM base AS b
    JOIN ref_useful_life AS u
      ON u.ticker = b.ticker
     AND CAST(u.effective_date AS DATE) >= b.cal_q                                 -- the effective date falls within
     AND CAST(u.effective_date AS DATE) <  b.cal_q + INTERVAL 3 MONTH              -- the calendar quarter
    GROUP BY b.ticker, b.cal_q
)
SELECT
    b.*,
    b.dep_yoy - b.revenue_yoy                                        AS dep_minus_revenue_growth, -- > 0: margin pressure
    p.useful_life_change                                             -- NULL except in quarters with a change
FROM base AS b
LEFT JOIN policy AS p
  ON p.ticker = b.ticker
 AND p.cal_q  = b.cal_q
ORDER BY b.ticker, b.cal_q;

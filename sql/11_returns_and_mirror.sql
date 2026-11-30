-- =====================================================================================
-- 11_returns_and_mirror.sql  ·  H4 and H5: does the return arrive? does NVIDIA follow capex?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   H4 (return): if the investment works, it should bring new revenue with some lag.
--     D1 asset_turnover          TTM revenue / average net PP&E (dollars of sales per dollar installed)
--     D2 incr_rev_per_capex_lagK year-on-year increase in TTM revenue / TTM capex K quarters ago
--                                (K = 4, 8, 12). "Each dollar invested K quarters ago, how much new
--                                annual revenue does it bring today?". Three lags are tested because the result
--                                depends a lot on which one is chosen.
--     D3 operating_margin
--   H5 (mirror): the big four's capex is, to a large extent, NVIDIA's revenue.
--     E1 correlation between the 4 companies' aggregate capex and NVIDIA revenue with lag k (-4 to +4
--        quarters; negative = NVIDIA leads: it bills before the customer pays), in
--        levels and in growth rates. Two series that always grow correlate in
--        levels (spurious correlation): the growth-rate one is the one that counts.
--     E2 NVIDIA days sales outstanding (receivables / quarterly revenue x 91) and approximate
--        inventory days (inventory / revenue x 91; without cost of sales, it is an approximation).
--
-- INPUT   : mart_cash, core_fact_q
-- OUTPUT  : mart_returns, mart_nvda_series, mart_nvda_mirror
-- TECHNIQUES: several self-joins with different lags, aggregate CORR(), CROSS JOIN of lags
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOCK 1 · mart_returns (H4)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_returns AS
WITH b AS (                                                        -- TTM + period-end PP&E
    SELECT c.*, q.ppe_net
    FROM mart_cash AS c
    JOIN core_fact_q AS q USING (ticker, q_idx)
)
SELECT
    t.ticker,
    t.cal_q,
    t.q_idx,
    t.revenue_ttm,
    t.revenue_ttm - p4.revenue_ttm                                   AS revenue_increase_yoy,
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p4.capex_ttm, 0)       AS incr_rev_per_capex_lag4,   -- D2, K = 4
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p8.capex_ttm, 0)       AS incr_rev_per_capex_lag8,   -- D2, K = 8
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p12.capex_ttm, 0)      AS incr_rev_per_capex_lag12,  -- D2, K = 12
    (t.operating_income_ttm - p4.operating_income_ttm)
        / NULLIF(p8.capex_ttm, 0)                                    AS incr_opinc_per_capex_lag8, -- operating-income version
    t.revenue_ttm / NULLIF((t.ppe_net + p4.ppe_net) / 2, 0)          AS asset_turnover,            -- D1
    t.operating_income_ttm / NULLIF(t.revenue_ttm, 0)                AS operating_margin           -- D3
FROM b AS t
LEFT JOIN b AS p4  ON p4.ticker  = t.ticker AND p4.q_idx  = t.q_idx - 4     -- 1 year ago
LEFT JOIN b AS p8  ON p8.ticker  = t.ticker AND p8.q_idx  = t.q_idx - 8     -- 2 years ago
LEFT JOIN b AS p12 ON p12.ticker = t.ticker AND p12.q_idx = t.q_idx - 12    -- 3 years ago
ORDER BY t.ticker, t.cal_q;


-- -------------------------------------------------------------------------------------
-- BLOCK 2 · mart_nvda_series: the big four's capex vs NVIDIA (H5)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_nvda_series AS
WITH
spenders AS (                                                      -- aggregate capex per calendar quarter
    SELECT q_idx, cal_q, SUM(capex) AS capex_big4
    FROM core_fact_q
    WHERE ticker IN ('AMZN', 'GOOGL', 'META', 'MSFT')
      AND capex IS NOT NULL
    GROUP BY q_idx, cal_q
    HAVING COUNT(*) = 4                                            -- only if all 4 are present
),
nvda AS (
    SELECT q_idx, revenue AS nvda_revenue, accounts_receivable, inventory
    FROM core_fact_q
    WHERE ticker = 'NVDA' AND revenue IS NOT NULL
)
SELECT
    s.q_idx,
    s.cal_q,
    s.capex_big4,
    s.capex_big4 / NULLIF(s4.capex_big4, 0) - 1                    AS capex_big4_yoy,
    n.nvda_revenue,
    n.nvda_revenue / NULLIF(n4.nvda_revenue, 0) - 1                AS nvda_revenue_yoy,
    n.accounts_receivable / NULLIF(n.nvda_revenue, 0) * 91         AS nvda_days_receivable,  -- E2
    n.inventory / NULLIF(n.nvda_revenue, 0) * 91                   AS nvda_days_inventory_proxy
FROM spenders AS s
LEFT JOIN spenders AS s4 ON s4.q_idx = s.q_idx - 4                 -- the same quarter one year earlier
LEFT JOIN nvda     AS n  ON n.q_idx  = s.q_idx
LEFT JOIN nvda     AS n4 ON n4.q_idx = s.q_idx - 4
ORDER BY s.q_idx;


-- -------------------------------------------------------------------------------------
-- BLOCK 3 · mart_nvda_mirror: correlation with lag k (E1)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_nvda_mirror AS
SELECT
    k.lag_q,                                                       -- NVIDIA k quarters after capex
    COUNT(*)                                                       AS n_pairs,
    CORR(c.capex_big4, n.nvda_revenue)                             AS corr_levels,   -- misleading: both rise
    CORR(c.capex_big4_yoy, n.nvda_revenue_yoy)                     AS corr_growth    -- the one that matters
FROM mart_nvda_series AS c
CROSS JOIN range(-4, 5) AS k(lag_q)                                -- lags -4..+4 (negative: NVIDIA leads)
JOIN mart_nvda_series AS n
  ON n.q_idx = c.q_idx + k.lag_q                                   -- NVIDIA revenue k quarters later
WHERE c.cal_q >= DATE '2016-01-01'
  AND c.capex_big4_yoy IS NOT NULL
  AND n.nvda_revenue_yoy IS NOT NULL
GROUP BY k.lag_q
ORDER BY k.lag_q;

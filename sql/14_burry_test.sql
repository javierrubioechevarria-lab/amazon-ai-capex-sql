-- =====================================================================================
-- 14_burry_test.sql  ·  Testing the public thesis on useful lives
-- =====================================================================================
-- WHAT THIS STEP DOES
--   In November 2025 Michael Burry argued, in a post on X, that the big platforms
--   inflate their earnings by extending the useful life of servers and network equipment. He estimated about 176,000 M$ of
--   understated depreciation in 2026-2028 for FIVE companies (Amazon, Microsoft, Alphabet, Meta and
--   Oracle) and earnings overstated in 2028 by ~27 % at Oracle and ~21 % at Meta. NOTE: it is not "20 % of
--   combined earnings", as some outlets repeat. Source: press (Fortune, Business Insider); the
--   original post on X could not be read. Our group does NOT include Oracle.
--   Here the question is asked with our data:
--     "If these companies depreciated their investment over 4 years instead of 6, how much more depreciation
--      would they have in the next 12 quarters and what share of their operating income would it be?"
--   It also lists what each company DECLARED its own useful-life changes moved.
--
-- HOW TO READ IT (important for the interview)
--   The model applies the useful life to ALL capex, including land and buildings, which actually
--   last 25-40 years. That makes it an UPPER BOUND: the real effect, limited to servers and network equipment,
--   would be smaller. So the result is given as a RANGE depending on how much of capex is servers:
--     share_stock_2025 = 0.32   servers and networking / Amazon's gross property and equipment at end-2025
--                               (172,492 of 534,098 M$, 2025 10-K). It measures the STOCK: lower bound.
--     share_flow_2025  = 0.424  gross increase in servers / total gross increase in 2025
--                               (59,336 of 140,043 M$). It measures NEW investment, which is more AI-heavy.
--     all_capex        = 1.00   all capex at 4 years: extreme upper bound (not realistic).
--   NOTE: the shares are Amazon's and are applied to all four companies for lack of a comparable
--   breakdown in the SEC data. It is a declared assumption, not a figure for each company.
--   Each company is compared with itself (4 vs 6 years), with a 4-quarter construction
--   lag and capex held constant at the current pace.
--
-- INPUT   : mart_capex_series, mart_cash, ref_useful_life
-- OUTPUT  : mart_burry_test       -> per company and in total
--           mart_declared_changes -> declared effects of useful-life changes (all companies)
-- TECHNIQUES: cohort projection with two lives at once, aggregation with FILTER,
--           GROUPING SETS for the total row within each share scenario
-- =====================================================================================

CREATE OR REPLACE TABLE mart_burry_test AS
WITH
spenders AS (SELECT * FROM (VALUES ('AMZN'), ('GOOGL'), ('META'), ('MSFT')) AS v(ticker)),
lives AS (SELECT * FROM (VALUES (16, 'life_4y'), (24, 'life_6y')) AS v(life_q, life_case)),
server_share AS (                                                  -- which part of capex is "servers"
    SELECT * FROM (VALUES (0.32,  'share_stock_2025', 1),
                          (0.424, 'share_flow_2025',  2),
                          (1.00,  'all_capex',        3)) AS v(share, share_case, share_order)
),
last AS (
    SELECT ticker, MAX(q_idx) AS last_idx FROM mart_capex_series
    WHERE ticker IN (SELECT ticker FROM spenders) GROUP BY ticker
),
run_rate AS (                                                      -- average capex of the last 4 quarters
    SELECT s.ticker, AVG(s.capex) AS capex_q
    FROM mart_capex_series AS s JOIN last AS l USING (ticker)
    WHERE s.q_idx > l.last_idx - 4
    GROUP BY s.ticker
),
series AS (                                                        -- history + 12 quarters at a constant pace
    SELECT s.ticker, s.q_idx, s.capex
    FROM mart_capex_series AS s WHERE s.ticker IN (SELECT ticker FROM spenders)
    UNION ALL
    SELECT l.ticker, l.last_idx + h.h, r.capex_q
    FROM last AS l JOIN run_rate AS r USING (ticker) CROSS JOIN range(1, 13) AS h(h)
),
proj AS (                                                          -- depreciation over the next 12 quarters
    SELECT l.ticker, v.life_case, h.h AS horizon,
           SUM(s.capex) / v.life_q AS dep_model
    FROM last AS l
    CROSS JOIN lives AS v
    CROSS JOIN range(1, 13) AS h(h)
    JOIN series AS s
      ON s.ticker = l.ticker
     AND s.q_idx BETWEEN l.last_idx + h.h - 4 - v.life_q AND l.last_idx + h.h - 4 - 1   -- 4 quarters of construction
    GROUP BY l.ticker, v.life_case, v.life_q, h.h
    HAVING COUNT(s.capex) = v.life_q
),
latest AS (                                                        -- operating income over the last 12 months
    SELECT ticker, operating_income_ttm
    FROM mart_cash
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY q_idx DESC) = 1
),
by_company AS (
    SELECT
        p.ticker,
        SUM(p.dep_model) FILTER (WHERE p.life_case = 'life_4y')    AS dep_12q_if_4y,
        SUM(p.dep_model) FILTER (WHERE p.life_case = 'life_6y')    AS dep_12q_if_6y,
        MAX(c.operating_income_ttm) * 3                             AS opinc_3y_flat            -- operating income held constant for 3 years
    FROM proj AS p
    JOIN latest AS c ON c.ticker = p.ticker
    GROUP BY p.ticker
)
SELECT
    w.share_case,
    MAX(w.share)                                                    AS server_share,
    COALESCE(b.ticker, 'TOTAL 4')                                   AS ticker,   -- the row with no company = total
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y) * MAX(w.share)          AS extra_dep_12q,
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y) * MAX(w.share)
        / SUM(b.opinc_3y_flat)                                      AS pct_opinc_3y,
    SUM(b.dep_12q_if_4y - b.dep_12q_if_6y)                          AS extra_dep_all_capex   -- reference
FROM by_company AS b
CROSS JOIN server_share AS w                                        -- each company x each share
GROUP BY GROUPING SETS ((w.share_case, b.ticker), (w.share_case))   -- detail + total per share
ORDER BY MAX(w.share_order), ticker;


CREATE OR REPLACE TABLE mart_declared_changes AS
SELECT
    ticker,
    CAST(effective_date AS DATE)                    AS effective_date,
    asset_class,
    old_life_years::VARCHAR                         AS old_life_years,
    new_life_years::VARCHAR                         AS new_life_years,
    -stated_depreciation_change_usd / 1e6           AS profit_effect_musd,     -- + = raises operating income
    verified_in_10k,                                -- 'yes' = read in the 10-K; 'no' = press only
    impact_note,
    source_url
FROM ref_useful_life
ORDER BY ticker, effective_date;

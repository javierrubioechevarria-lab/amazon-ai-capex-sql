-- =====================================================================================
-- 12_market_and_scorecard.sql  ·  H6 (market) and synthesis: exposure ranking
-- =====================================================================================
-- WHAT THIS STEP DOES
--   PART A (H6, descriptive annex): does the stock react worse in quarters when
--   capex grows faster than revenue? The stock's return is measured against QQQ
--   (Nasdaq-100) between the close before the filing and the close of the following day.
--   Assumption: the 10-Q/10-K date is used as the earnings date. Companies publish
--   results on the same day or the day before; the window [previous close, next day]
--   covers both cases. Without consensus expectations we cannot talk about "surprise":
--   it is a DESCRIPTION, not a cause.
--
--   PART B (synthesis): exposure ranking with the 3 candidate alerts:
--     1. cash_coverage (A3)              capex / operating cash flow      -> higher = more exposed
--     2. wall_pct_operating_income (B6)  depreciation wall (stop_today) -> higher = more exposed
--     3. incr_rev_per_capex_lag8 (D2)    incremental return          -> lower = more exposed
--   Sum of ranks (no invented weights). Robustness: repeated in 8 cases = 2 scenarios
--   (stop_today, flat_run_rate) x 4 life assumptions (implied, ±1 year, common 1+6 years).
--   Apple, the control, should come out least exposed: if not, the framework fails.
--
-- INPUT   : q01_filings, raw_prices, mart_cash, mart_dep_wall, mart_returns
-- OUTPUT  : mart_market_events, mart_market_summary, mart_scorecard, mart_scorecard_robustness
-- TECHNIQUES: ASOF JOIN (the closest price in time), RANK() OVER, conditional aggregation
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- PART A · BLOCK 1 · mart_market_events: stock reaction to each filing
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_market_events AS
WITH
events AS (                                                        -- one event per quarterly or annual filing
    SELECT
        ticker,
        form,
        period_end,
        filed_date,
        filed_date + 1                                     AS next_day,   -- to look up the following close
        year(period_end - INTERVAL 45 DAY) * 4
          + quarter(period_end - INTERVAL 45 DAY) - 1      AS q_idx   -- calendar quarter of the period
    FROM q01_filings
    WHERE form IN ('10-K', '10-Q')
      AND filed_date >= DATE '2018-01-10'                            -- prices are available from 2018-01-02
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker, period_end
                               ORDER BY filed_date) = 1             -- the first one published
),
px AS (                                                            -- adjusted prices
    SELECT ticker, CAST("date" AS DATE) AS d, adj_close
    FROM raw_prices
),
with_pre AS (                                                      -- last close BEFORE the filing day
    SELECT e.*, p.d AS pre_date, p.adj_close AS pre_px
    FROM events AS e
    ASOF JOIN px AS p
      ON p.ticker = e.ticker
     AND e.filed_date > p.d                                        -- ASOF: the closest date that satisfies this
),
with_post AS (                                                     -- first close from the following day on
    SELECT w.*, p.d AS post_date, p.adj_close AS post_px
    FROM with_pre AS w
    ASOF JOIN px AS p
      ON p.ticker = w.ticker
     AND w.next_day <= p.d                                         -- the first one on or after the following day
)
SELECT
    w.ticker,
    w.form,
    w.period_end,
    w.filed_date,
    w.q_idx,
    w.pre_date,
    w.post_date,
    w.post_px / w.pre_px - 1                                       AS stock_return,
    qp.adj_close / qa.adj_close - 1                                AS qqq_return,
    (w.post_px / w.pre_px - 1) - (qp.adj_close / qa.adj_close - 1) AS abnormal_return,   -- F1
    c.capex_yoy,
    c.revenue_yoy,
    c.capex_yoy - c.revenue_yoy                                    AS capex_minus_revenue_growth,
    (c.capex_yoy - c.revenue_yoy) > 0                              AS capex_runs_ahead           -- quarter flag
FROM with_post AS w
JOIN px AS qa ON qa.ticker = 'QQQ' AND qa.d = w.pre_date           -- QQQ on the same dates
JOIN px AS qp ON qp.ticker = 'QQQ' AND qp.d = w.post_date
LEFT JOIN mart_cash AS c ON c.ticker = w.ticker AND c.q_idx = w.q_idx
ORDER BY w.ticker, w.filed_date;


-- -------------------------------------------------------------------------------------
-- PART A · BLOCK 2 · mart_market_summary: average per company and quarter type
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_market_summary AS
SELECT
    ticker,
    COUNT(*)                                                          AS n_events,
    AVG(abnormal_return) FILTER (WHERE capex_runs_ahead)              AS avg_abn_when_capex_ahead,
    COUNT(*)             FILTER (WHERE capex_runs_ahead)              AS n_capex_ahead,
    AVG(abnormal_return) FILTER (WHERE NOT capex_runs_ahead)          AS avg_abn_otherwise,
    COUNT(*)             FILTER (WHERE NOT capex_runs_ahead)          AS n_otherwise,
    CORR(abnormal_return, capex_minus_revenue_growth)                 AS corr_abn_vs_gap
FROM mart_market_events
GROUP BY ticker
ORDER BY ticker;


-- -------------------------------------------------------------------------------------
-- PART B · BLOCK 3 · mart_scorecard_robustness: ranking with three useful lives
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_scorecard_robustness AS
WITH
peers AS (SELECT * FROM (VALUES ('AMZN'), ('GOOGL'), ('META'), ('MSFT'), ('AAPL')) AS v(ticker)),
common_q AS (                                                      -- last quarter all 5 have
    SELECT MAX(q_idx) AS q_idx
    FROM (SELECT q_idx FROM mart_cash WHERE ticker IN (SELECT ticker FROM peers)
          GROUP BY q_idx HAVING COUNT(DISTINCT ticker) = 5)
),
metrics AS (
    SELECT
        p.ticker,
        w.scenario,
        w.life_case,
        c.cal_q,
        c.cash_coverage,                                            -- alert 1
        w.wall_pct_operating_income,                                -- alert 2
        r.incr_rev_per_capex_lag8                                   -- alert 3
    FROM peers AS p
    JOIN mart_cash    AS c ON c.ticker = p.ticker AND c.q_idx = (SELECT q_idx FROM common_q)
    JOIN mart_returns AS r ON r.ticker = p.ticker AND r.q_idx = c.q_idx
    JOIN mart_dep_wall AS w ON w.ticker = p.ticker
                           AND w.life_case IN ('implied_minus_1y', 'implied', 'implied_plus_1y',
                                               'common_lag1y_6y')   -- 4 assumptions x 2 scenarios = 8 cases
),
ranked AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY cash_coverage DESC)            AS rank_cash,     -- 1 = most exposed
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY wall_pct_operating_income DESC) AS rank_wall,
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY incr_rev_per_capex_lag8 ASC)    AS rank_return
    FROM metrics
)
SELECT
    *,
    rank_cash + rank_wall + rank_return                                              AS exposure_score, -- lower = more exposed
    RANK() OVER (PARTITION BY scenario, life_case
                 ORDER BY rank_cash + rank_wall + rank_return)                        AS exposure_rank
FROM ranked
ORDER BY scenario, life_case, exposure_rank;


-- -------------------------------------------------------------------------------------
-- PART B · BLOCK 4 · mart_scorecard: the main ranking and whether it changes with the useful life
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_scorecard AS
SELECT
    s.ticker,
    s.cal_q,
    s.cash_coverage,
    s.wall_pct_operating_income,
    s.incr_rev_per_capex_lag8,
    s.rank_cash,
    s.rank_wall,
    s.rank_return,
    s.exposure_score,
    s.exposure_rank,
    MIN(r.exposure_rank)                                          AS best_rank_any_case,   -- best position across the 8 cases
    MAX(r.exposure_rank)                                          AS worst_rank_any_case,  -- worst position across the 8 cases
    COUNT(*) FILTER (WHERE r.exposure_rank = 1)                   AS n_cases_most_exposed, -- in how many it comes 1st
    MIN(r.exposure_rank) = MAX(r.exposure_rank)                   AS rank_is_robust        -- same position in all 8
FROM mart_scorecard_robustness AS s
JOIN mart_scorecard_robustness AS r ON r.ticker = s.ticker
WHERE s.life_case = 'common_lag1y_6y'                             -- main case: same assumption for all
  AND s.scenario  = 'stop_today'                                  -- and only what is already committed
-- Why the common assumption and not each company's implied life: in the first pass Alphabet
-- came 1st only with its own calibration, which is the model's worst (24 % error) and has its
-- lag at the edge of the grid. To COMPARE companies, one assumption for all is more
-- defensible; the individual calibrations remain as sensitivity (the other 7 cases).
GROUP BY ALL
ORDER BY s.exposure_rank;

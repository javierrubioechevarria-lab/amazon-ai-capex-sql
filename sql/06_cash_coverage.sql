-- =====================================================================================
-- 06_cash_coverage.sql  ·  H1: is the investment paid for with the cash the business generates?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   Hypothesis H1: capex already exceeds (or is close to) operating cash flow.
--   For each company and quarter, metrics A1-A6 are computed over the "trailing twelve months"
--   (TTM = sum of the last 4 quarters), which removes seasonality (e.g. Amazon's
--   fourth quarter) and allows quarter-to-quarter comparison.
--
-- METRICS
--   A1 capex_ttm                    capex over the last 12 months
--   A2 capex_intensity              capex / revenue
--   A3 cash_coverage                capex / operating cash flow  (>100 % = not self-funded)
--      cash_coverage_adj            (capex + finance-lease principal) / operating cash flow
--                                   (only AMZN, META and NVDA report it separately: see Q02)
--                                   LIMITATION: the principal is debt being REPAID on old additions,
--                                   not the NEW capacity coming in through leases. It is a proxy for
--                                   cash outflow, not for investment. For Amazon, new investment through
--                                   leases is in ref_amzn_segments (finance_lease_additions, Q13).
--      cash_coverage_ex_sbc         capex / (operating cash flow - stock-based compensation)
--                                   Stock-based compensation (SBC) is a real expense that does not leave
--                                   as cash: it is added back in operating cash flow. If the company buys
--                                   back shares to avoid dilution, that cost reappears as buybacks. Removing it
--                                   gives coverage "as if employees were paid in cash".
--   A4 fcf_ttm                      operating cash flow - capex
--      fcf_after_sbc_ttm            FCF - stock-based compensation (conservative reading)
--   A5 fcf_after_shareholders_ttm   FCF - buybacks - dividends (if < 0: debt or accumulated cash)
--   A6 net_cash                     cash + short-term investments - debt (period-end balance)
--   Year-on-year growth of capex, revenue and operating cash flow.
--
-- INPUT   : core_fact_q
-- OUTPUT  : mart_cash -> one row per company and quarter with 4 complete quarters
-- TECHNIQUES: RANGE windows over an integer index (robust to gaps), named WINDOW,
--           COUNT() OVER to require 4 quarters, self-join for year-on-year, NULLIF
-- =====================================================================================

CREATE OR REPLACE TABLE mart_cash AS
WITH ttm AS (
    SELECT
        ticker,
        cal_q,
        q_idx,
        SUM(revenue)                             OVER w AS revenue_ttm,       -- sum of 4 quarters
        COUNT(revenue)                           OVER w AS n_q_revenue,       -- how many quarters are actually there
        SUM(operating_income)                    OVER w AS operating_income_ttm,
        SUM(operating_cash_flow)                 OVER w AS ocf_ttm,
        COUNT(operating_cash_flow)               OVER w AS n_q_ocf,
        SUM(capex)                               OVER w AS capex_ttm,
        COUNT(capex)                             OVER w AS n_q_capex,
        SUM(depreciation_amortization)           OVER w AS dep_ttm,
        SUM(stock_based_comp)                    OVER w AS sbc_ttm,           -- stock-based compensation, 12 months
        COUNT(stock_based_comp)                  OVER w AS n_q_sbc,
        SUM(COALESCE(buybacks, 0))               OVER w AS buybacks_ttm,      -- no figure = no buybacks
        SUM(COALESCE(dividends, 0))              OVER w AS dividends_ttm,     -- no figure = no dividend paid
        SUM(COALESCE(finance_lease_principal,0)) OVER w AS finance_lease_ttm,
        cash
          + COALESCE(short_term_investments, 0)
          - COALESCE(debt_noncurrent, 0)
          - COALESCE(debt_current, 0)
          - COALESCE(commercial_paper, 0)               AS net_cash           -- balance, not summed over 12 months
    FROM core_fact_q
    WINDOW w AS (                                                             -- named window, reused
        PARTITION BY ticker                                                   -- each company separately
        ORDER BY q_idx                                                        -- in time order
        RANGE BETWEEN 3 PRECEDING AND CURRENT ROW                             -- RANGE: 3 calendar quarters
    )                                                                         -- back (if one is missing, it does not take another)
)
SELECT
    t.ticker,
    t.cal_q,
    t.q_idx,
    t.revenue_ttm,
    t.operating_income_ttm,
    t.ocf_ttm,
    t.capex_ttm,                                                              -- A1
    t.dep_ttm,
    CASE WHEN t.n_q_sbc = 4 THEN t.sbc_ttm END             AS sbc_ttm,                 -- NULL if any quarter is missing
    t.buybacks_ttm,
    t.dividends_ttm,
    t.finance_lease_ttm,
    t.ticker IN ('AMZN', 'META', 'NVDA')                    AS finance_lease_reported, -- does it report it separately?
    t.capex_ttm / NULLIF(t.revenue_ttm, 0)                 AS capex_intensity,         -- A2
    t.capex_ttm / NULLIF(t.ocf_ttm, 0)                     AS cash_coverage,           -- A3
    (t.capex_ttm + t.finance_lease_ttm)
        / NULLIF(t.ocf_ttm, 0)                             AS cash_coverage_adj,       -- A3 adjusted
    t.ocf_ttm - t.capex_ttm                                AS fcf_ttm,                 -- A4
    t.ocf_ttm - t.capex_ttm - t.finance_lease_ttm          AS fcf_adj_ttm,             -- A4 adjusted
    CASE WHEN t.n_q_sbc = 4
         THEN t.ocf_ttm - t.capex_ttm - t.sbc_ttm END      AS fcf_after_sbc_ttm,       -- A4 after SBC
    CASE WHEN t.n_q_sbc = 4
         THEN t.capex_ttm / NULLIF(t.ocf_ttm - t.sbc_ttm, 0)
    END                                                    AS cash_coverage_ex_sbc,    -- A3 excluding SBC
    CASE WHEN t.n_q_sbc = 4
         THEN t.sbc_ttm / NULLIF(t.revenue_ttm, 0) END     AS sbc_pct_revenue,         -- weight of SBC
    t.ocf_ttm - t.capex_ttm
        - t.buybacks_ttm - t.dividends_ttm                 AS fcf_after_shareholders_ttm, -- A5
    t.net_cash,                                                                        -- A6
    t.capex_ttm   / NULLIF(p.capex_ttm, 0)   - 1           AS capex_yoy,               -- year-on-year growth
    t.revenue_ttm / NULLIF(p.revenue_ttm, 0) - 1           AS revenue_yoy,
    t.ocf_ttm     / NULLIF(p.ocf_ttm, 0)     - 1           AS ocf_yoy
FROM ttm AS t
LEFT JOIN ttm AS p                                                            -- p = same figure one year earlier
  ON p.ticker = t.ticker
 AND p.q_idx  = t.q_idx - 4                                                   -- exactly 4 quarters back
 AND p.n_q_capex = 4 AND p.n_q_revenue = 4 AND p.n_q_ocf = 4                  -- only if that year was complete
WHERE t.n_q_revenue = 4                                                       -- only rows with 12 complete months
  AND t.n_q_ocf = 4
  AND t.n_q_capex = 4
ORDER BY t.ticker, t.cal_q;

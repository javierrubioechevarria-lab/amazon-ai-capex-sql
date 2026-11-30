-- =====================================================================================
-- 05_calendarize_wide.sql  ·  Calendar quarter and wide table
-- =====================================================================================
-- WHAT THIS STEP DOES
--   Each company has its own fiscal year: Microsoft closes in June, Apple in September and
--   NVIDIA at the end of January. To compare them everything must be moved to CALENDAR QUARTERS
--   (Jan-Mar, Apr-Jun...). Then the data goes from long format (one row per concept) to
--   wide format (one column per concept), which is how it is analysed.
--
-- CALENDARIZATION RULE
--   calendar quarter = quarter of (period end date - 45 days)
--   Examples: NVIDIA closes on 30-Apr -> 16-Mar -> Q1. Apple 31-Dec -> 16-Nov -> Q4.
--   An NVIDIA fiscal quarter (Feb-Apr) has 2 of its 3 months in Q1: it is assigned to Q1.
--   (SEC dates are already rounded to month end.)
--
-- INPUT   : core_fact_fq
-- OUTPUT  : core_fact_q_long -> one row per company, concept and calendar quarter
--           core_fact_q      -> one row per company and calendar quarter, one column per concept
-- TECHNIQUES: date arithmetic, date_trunc, conditional aggregation (equivalent to PIVOT),
--           integer quarter index so RANGE windows can be used
-- =====================================================================================

CREATE OR REPLACE TABLE core_fact_q_long AS
SELECT
    ticker,
    concept,
    kind,
    ddate                                                         AS period_end,  -- actual fiscal period end
    date_trunc('quarter', ddate - INTERVAL 45 DAY)::DATE          AS cal_q,       -- first day of the calendar quarter
    year(ddate - INTERVAL 45 DAY) * 4
      + quarter(ddate - INTERVAL 45 DAY) - 1                      AS q_idx,       -- integer index: 2025Q1 = 8100
    value,
    method
FROM core_fact_fq;


CREATE OR REPLACE TABLE core_fact_q AS
SELECT
    ticker,
    cal_q,                                                        -- calendar quarter
    q_idx,                                                        -- integer index (consecutive across quarters)
    MAX(period_end)                                               AS period_end,   -- fiscal period end of that quarter
    -- conditional aggregation: each column takes the value of one concept (equivalent to PIVOT)
    MAX(value) FILTER (WHERE concept = 'revenue')                 AS revenue,
    MAX(value) FILTER (WHERE concept = 'operating_income')        AS operating_income,
    MAX(value) FILTER (WHERE concept = 'net_income')              AS net_income,
    MAX(value) FILTER (WHERE concept = 'operating_cash_flow')     AS operating_cash_flow,
    MAX(value) FILTER (WHERE concept = 'capex')                   AS capex,
    MAX(value) FILTER (WHERE concept = 'depreciation_amortization') AS depreciation_amortization,
    MAX(value) FILTER (WHERE concept = 'stock_based_comp')        AS stock_based_comp,   -- stock-based compensation (non-cash)
    MAX(value) FILTER (WHERE concept = 'buybacks')                AS buybacks,
    MAX(value) FILTER (WHERE concept = 'dividends')               AS dividends,
    MAX(value) FILTER (WHERE concept = 'debt_issued')             AS debt_issued,
    MAX(value) FILTER (WHERE concept = 'debt_repaid')             AS debt_repaid,
    MAX(value) FILTER (WHERE concept = 'finance_lease_principal') AS finance_lease_principal,
    MAX(value) FILTER (WHERE concept = 'ppe_net')                 AS ppe_net,
    MAX(value) FILTER (WHERE concept = 'cash')                    AS cash,
    MAX(value) FILTER (WHERE concept = 'short_term_investments')  AS short_term_investments,
    MAX(value) FILTER (WHERE concept = 'debt_noncurrent')         AS debt_noncurrent,
    MAX(value) FILTER (WHERE concept = 'debt_current')            AS debt_current,
    MAX(value) FILTER (WHERE concept = 'commercial_paper')        AS commercial_paper,
    MAX(value) FILTER (WHERE concept = 'accounts_receivable')     AS accounts_receivable,
    MAX(value) FILTER (WHERE concept = 'inventory')               AS inventory
FROM core_fact_q_long
GROUP BY ticker, cal_q, q_idx                                     -- one row per company and quarter
ORDER BY ticker, cal_q;

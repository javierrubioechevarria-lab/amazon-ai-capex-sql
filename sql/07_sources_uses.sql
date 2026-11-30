-- =====================================================================================
-- 07_sources_uses.sql  ·  H3: where does the money come from and where does it go?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   Hypothesis H3: to pay for the investment, companies cut shareholder returns
--   or take on more debt. A "sources and uses" is built per calendar year:
--     SOURCES: operating cash flow, long-term debt issuance
--     USES   : capex, buybacks, dividends, debt repayment, finance-lease
--              principal
--   and the weight of each use in the total. The "funding gap" is how much uses exceed
--   operating cash flow: what has to be covered with debt or accumulated cash.
--
-- LIMITATIONS (see Q02): long-term debt only (Amazon also has short-term debt);
--   Alphabet includes leases in "repayments of debt"; Microsoft does not separate them.
--
-- INPUT   : core_fact_q
-- OUTPUT  : mart_sources_uses      -> long format: company, year, item, side, amount, weight
--           mart_funding_gap       -> one row per company and year: uses - operating cash flow
-- TECHNIQUES: GROUP BY + HAVING for complete years, UNPIVOT (columns to rows),
--           share of total with SUM() OVER (PARTITION BY)
-- =====================================================================================

CREATE OR REPLACE TABLE mart_sources_uses AS
WITH yearly AS (                                                  -- one row per company and calendar year
    SELECT
        ticker,
        year(cal_q)                                     AS yr,
        SUM(operating_cash_flow)                        AS operating_cash_flow,
        SUM(COALESCE(debt_issued, 0))                   AS debt_issued,
        SUM(capex)                                      AS capex,
        SUM(COALESCE(buybacks, 0))                      AS buybacks,
        SUM(COALESCE(dividends, 0))                     AS dividends,
        SUM(COALESCE(debt_repaid, 0))                   AS debt_repaid,
        SUM(COALESCE(finance_lease_principal, 0))       AS finance_lease_principal
    FROM core_fact_q
    WHERE cal_q >= DATE '2015-01-01'
    GROUP BY ticker, year(cal_q)
    HAVING COUNT(operating_cash_flow) = 4                         -- only years with all 4 quarters
       AND COUNT(capex) = 4
),
long AS (                                                         -- columns to rows (UNPIVOT)
    SELECT ticker, yr, item, amount
    FROM yearly
    UNPIVOT (amount FOR item IN (                                 -- 'item' = column name, 'amount' = value
        operating_cash_flow, debt_issued, capex, buybacks,
        dividends, debt_repaid, finance_lease_principal))
)
SELECT
    ticker,
    yr,
    item,
    CASE WHEN item IN ('operating_cash_flow', 'debt_issued')
         THEN 'source' ELSE 'use' END                             AS side,       -- source or use
    amount,
    amount / NULLIF(SUM(amount) OVER (PARTITION BY ticker, yr,
         CASE WHEN item IN ('operating_cash_flow', 'debt_issued')
              THEN 'source' ELSE 'use' END), 0)                  AS share_of_side -- weight within its side
FROM long
ORDER BY ticker, yr, side, amount DESC;


CREATE OR REPLACE TABLE mart_funding_gap AS
SELECT
    ticker,
    yr,
    SUM(amount) FILTER (WHERE side = 'use')                       AS total_uses,
    SUM(amount) FILTER (WHERE item = 'operating_cash_flow')       AS operating_cash_flow,
    SUM(amount) FILTER (WHERE side = 'use')
      - SUM(amount) FILTER (WHERE item = 'operating_cash_flow')   AS funding_gap,       -- > 0: outside money is needed
    SUM(amount) FILTER (WHERE item = 'capex')
      / NULLIF(SUM(amount) FILTER (WHERE side = 'use'), 0)        AS capex_share_of_uses,
    SUM(amount) FILTER (WHERE item IN ('buybacks', 'dividends'))
      / NULLIF(SUM(amount) FILTER (WHERE side = 'use'), 0)        AS shareholder_share_of_uses
FROM mart_sources_uses
GROUP BY ticker, yr
ORDER BY ticker, yr;

-- =====================================================================================
-- 01_universe.sql  ·  Universe of filings
-- =====================================================================================
-- WHAT THIS STEP DOES
--   Before computing anything we need to know which filings we have for each company.
--   Question: do I have exactly one filing per company and period, and what time span?
--   If there are gaps or duplicates here, everything downstream will be wrong.
--
-- INPUT   : raw_sub (one filing per row, all text) and ref_company (our companies)
-- OUTPUT  : q01_filings           -> one filing per row, with proper types
--           q01_universe          -> one row per company: how many filings, of which type, from/to
--           q01_duplicate_periods -> company-period with more than one filing (to investigate)
-- TECHNIQUES: JOIN with type casting, LEFT JOIN, conditional aggregation (COUNT FILTER),
--           GROUP BY + HAVING, STRING_AGG
-- FINDINGS (see docs/decision_log.md):
--   * 8-K and 11-K are not the company's accounts -> excluded in Q03.
--   * Google Inc (CIK 1288776) filed the accounts until Alphabet was created in Oct 2015.
--   * The Sep 2015 10-Q appears twice (Google Inc and Alphabet) -> Alphabet's is kept.
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOCK 1 · q01_filings: our companies' filings, with proper types
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_filings AS                    -- creates (or replaces) the output table
SELECT
    c.ticker,                                             -- ticker (GOOGL groups Google Inc and Alphabet)
    TRY_CAST(s.cik AS BIGINT)            AS cik,          -- SEC code of the filer; text -> number
    s.adsh,                                               -- accession number: unique filing identifier
    s.form,                                               -- form type: 10-K, 10-Q, 8-K, 11-K...
    strptime(s.period, '%Y%m%d')::DATE   AS period_end,   -- filing period end date; '20250930' -> date
    s.fy,                                                 -- fiscal year as labelled by the company
    s.fp,                                                 -- fiscal period: Q1, Q2, Q3 or FY
    strptime(s.filed, '%Y%m%d')::DATE    AS filed_date,   -- day the filing reached the SEC
    s.prevrpt,                                            -- 1 if a later filing replaced it
    s.source_quarter                                      -- which quarterly SEC zip it comes from
FROM raw_sub AS s                                         -- raw filings table
JOIN ref_company AS c                                     -- only our companies matter
  ON TRY_CAST(s.cik AS BIGINT) = c.cik;                   -- TRY_CAST: NULL instead of an error if the cast fails


-- -------------------------------------------------------------------------------------
-- BLOCK 2 · q01_universe: one row per company with its coverage
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_universe AS
SELECT
    c.ticker,                                                         -- company
    c.role,                                                           -- role: spender / supplier / control
    COUNT(f.adsh)                                       AS n_filings,     -- total filings (ignores NULL)
    COUNT(*) FILTER (WHERE f.form = '10-K')             AS n_10k,         -- annual filings
    COUNT(*) FILTER (WHERE f.form = '10-Q')             AS n_10q,         -- quarterly filings
    COUNT(*) FILTER (WHERE f.form LIKE '%/A')           AS n_amendments,  -- amendments (10-K/A, 10-Q/A)
    COUNT(*) FILTER (WHERE f.form NOT IN ('10-K', '10-Q')
                       AND f.form NOT LIKE '%/A')       AS n_other_forms, -- other documents (8-K, 11-K...)
    MIN(f.period_end)                                   AS first_period,  -- first period covered
    MAX(f.period_end)                                   AS last_period,   -- last period covered
    MAX(f.filed_date)                                   AS last_filed     -- last filing received
FROM (SELECT DISTINCT ticker, role FROM ref_company) AS c  -- DISTINCT: GOOGL has two CIKs and must not be double-counted
LEFT JOIN q01_filings AS f                                 -- LEFT: a company with no filings would show zeros
  ON f.ticker = c.ticker
GROUP BY c.ticker, c.role                                  -- one row per company
ORDER BY c.ticker;


-- -------------------------------------------------------------------------------------
-- BLOCK 3 · q01_duplicate_periods: company-period with more than one filing
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q01_duplicate_periods AS
SELECT
    ticker,
    period_end,
    COUNT(*)                                            AS n_filings,     -- filings for that period
    STRING_AGG(form || ' filed ' || filed_date::VARCHAR || ' (cik ' || cik::VARCHAR || ')',
               ' | ' ORDER BY filed_date)               AS filings        -- the conflicting filings, in one cell
FROM q01_filings
GROUP BY ticker, period_end                                -- group by company and period end date
HAVING COUNT(*) > 1                                        -- HAVING filters groups (WHERE would filter rows)
ORDER BY ticker, period_end;

-- =====================================================================================
-- 03_clean_facts.sql  ·  A single valid figure per company, concept and period
-- =====================================================================================
-- WHAT THIS STEP DOES
--   The num table repeats every figure many times: a 10-K carries the current year and the two
--   previous ones, every 10-Q carries last year's quarter as a comparative, and if the company
--   restates a figure two versions appear. There are also segment and subsidiary figures
--   that are not the consolidated total. Here we keep ONE figure per
--   (company, concept, period end date, duration).
--
-- INPUT   : raw_num, q01_filings, ref_tag_map
-- OUTPUT  : stg_fact -> ticker, concept, statement, ddate, qtrs, value, priority, filed_date, adsh, tag
-- TECHNIQUES: chained CTEs, type casting, JOIN with a mapping table, QUALIFY + ROW_NUMBER
--
-- RULES (and why)
--   1. Only 10-K and 10-Q (and amendments): 8-K and 11-K are not the company's accounts (see Q01).
--   2. Only USD, no segment and no co-registrant: we want the consolidated total.
--   3. Duration consistent with the statement type: balances (qtrs = 0) for BS;
--      flows (qtrs from 1 to 4 quarters) for IS and CF.
--   4. If several candidates share the same key, the winner is:
--        a) the highest-priority tag in the map (the definition we want),
--        b) within it, the most recent version (it includes restatements),
--        c) if still tied, Alphabet over Google Inc (successor over predecessor).
--      Cost of rule b): we do not see what the market knew at each point in time (matters in Q12).
-- =====================================================================================

CREATE OR REPLACE TABLE stg_fact AS
WITH
filings AS (                                              -- valid filings (rule 1)
    SELECT adsh, ticker, cik, form, filed_date
    FROM q01_filings
    WHERE form IN ('10-K', '10-Q', '10-K/A', '10-Q/A')
),
facts AS (                                                -- figures with proper types (rule 2)
    SELECT
        n.adsh,
        n.tag,
        strptime(n.ddate, '%Y%m%d')::DATE   AS ddate,     -- end date of the figure's period
        CAST(n.qtrs AS INTEGER)             AS qtrs,      -- 0 = balance; 1..4 = number of quarters covered
        CAST(n.value AS DOUBLE)             AS value      -- amount in dollars
    FROM raw_num AS n
    WHERE n.uom = 'USD'                                   -- only monetary amounts in dollars
      AND COALESCE(n.segments, '') = ''                   -- no segment breakdown (consolidated total)
      AND COALESCE(n.coreg, '') = ''                      -- no co-registrant (no subsidiary figures)
      AND n.value IS NOT NULL                             -- drop empty cells
),
tagmap AS (                                               -- concept -> tag map with its priority
    SELECT concept, ticker, tag, CAST(priority AS INTEGER) AS priority, statement
    FROM ref_tag_map
),
matched AS (                                              -- each figure translated to its concept
    SELECT
        f.ticker,
        t.concept,
        t.statement,
        x.ddate,
        x.qtrs,
        x.value,
        t.priority,
        f.filed_date,
        f.cik,
        x.adsh,
        x.tag
    FROM facts AS x
    JOIN filings AS f ON f.adsh = x.adsh                  -- keep only figures from valid filings
    JOIN tagmap AS t                                      -- keep only the tags we care about
      ON t.ticker = f.ticker
     AND t.tag    = x.tag
    WHERE (t.statement = 'BS' AND x.qtrs = 0)             -- rule 3: the balance sheet holds balances...
       OR (t.statement <> 'BS' AND x.qtrs BETWEEN 1 AND 4) -- ...and income and cash flows hold durations
)
SELECT
    ticker, concept, statement, ddate, qtrs, value, priority, filed_date, cik, adsh, tag
FROM matched
QUALIFY ROW_NUMBER() OVER (                               -- QUALIFY filters on the result of a window function
    PARTITION BY ticker, concept, ddate, qtrs             -- one figure per key...
    ORDER BY priority ASC,                                -- ...the preferred tag wins (rule 4a)
             filed_date DESC,                             -- ...then the most recent version (4b)
             (cik = 1288776) ASC                          -- ...and Alphabet before Google Inc (4c): FALSE < TRUE
) = 1;

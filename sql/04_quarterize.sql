-- =====================================================================================
-- 04_quarterize.sql  ·  From year-to-date figures to single quarters
-- =====================================================================================
-- WHAT THIS STEP DOES
--   Companies do not always publish the single quarter. A 10-Q cash flow statement
--   is usually YEAR-TO-DATE from the start of the fiscal year (Q2 covers 6 months),
--   the fourth quarter has no 10-Q (only the annual figure in the 10-K), and Amazon also
--   publishes "trailing twelve months" figures. Here we get a figure for ONE quarter for each
--   company, concept and period end date.
--
-- THE KEY IDEA (interview question)
--   A figure with qtrs = k ending on date d covers the k quarters that end on d.
--   If you subtract the k-1 quarter figure ending on d - 3 months, both
--   start on the same day, so the difference is exactly the quarter ending on d:
--       quarter(d) = V(d, k) - V(d - 3 months, k - 1)
--   It works the same for Q2 (6 months - 3 months), Q4 (12 months from the 10-K - 9 months from Q3)
--   and for any fiscal calendar (Microsoft, Apple, NVIDIA). It is more general than a
--   LAG "within the fiscal year".
--
-- THE SECOND IDEA: implicit restatements
--   A 10-Q with the quarter (qtrs 1) and the year-to-date figure (qtrs k) implies, by subtraction, the
--   k-1 quarter year-to-date figure up to the previous period end, ALREADY RESTATED. Real example: Microsoft
--   reported depreciation of 13,061 M$ for Jul-Sep 2025; three months later its 6-month
--   year-to-date figure implied 8,147 M$ for that same quarter (it reclassified "other"). Without
--   the implicit version, the 4 quarters of fiscal 2026 do not add up to the annual figure.
--
-- INPUT   : stg_fact
-- OUTPUT  : core_fact_fq     -> ticker, concept, kind ('flow'/'balance'), ddate, value, method
--           core_fact_annual -> 4-quarter figures (fiscal year or trailing 12 months) for Q09
-- TECHNIQUES: self-join with date offsets, UNION ALL, QUALIFY with method priority
-- =====================================================================================

CREATE OR REPLACE TABLE core_fact_fq AS
WITH
flows AS (                                                -- flow concepts only (income and cash)
    SELECT ticker, concept, ddate, qtrs, value, filed_date, adsh, 0 AS is_implied
    FROM stg_fact
    WHERE statement <> 'BS'
),
implied AS (                                              -- implied earlier year-to-date figures, restated
    SELECT
        a.ticker,
        a.concept,
        last_day(a.ddate - INTERVAL 3 MONTH)::DATE  AS ddate,      -- previous quarter end
        a.qtrs - 1                                  AS qtrs,       -- one quarter shorter
        a.value - b.value                           AS value,      -- year-to-date - quarter = previous year-to-date
        a.filed_date,                                               -- date of the filing that implies it
        a.adsh,
        1                                           AS is_implied
    FROM flows AS a                                         -- a: k-quarter year-to-date figure
    JOIN flows AS b                                         -- b: single quarter from the SAME filing
      ON b.ticker  = a.ticker
     AND b.concept = a.concept
     AND b.ddate   = a.ddate
     AND b.adsh    = a.adsh                                 -- same filing: figures consistent with each other
     AND b.qtrs    = 1
    WHERE a.qtrs BETWEEN 2 AND 4
),
pool AS (                                                 -- all available figures, the most recent wins
    SELECT *
    FROM (SELECT * FROM flows UNION ALL SELECT * FROM implied)
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY ticker, concept, ddate, qtrs
        ORDER BY filed_date DESC,                           -- the most recent version
                 is_implied ASC                             -- if tied, the published one before the implied one
    ) = 1
),
direct AS (                                               -- quarter as published (or implied)
    SELECT ticker, concept, ddate, value,
           CASE WHEN is_implied = 1 THEN 'implied_restated' ELSE 'direct' END AS method,
           1 AS k                                           -- k = 1: preferred method
    FROM pool
    WHERE qtrs = 1
),
derived AS (                                              -- quarter as the difference of year-to-date figures
    SELECT
        cur.ticker,
        cur.concept,
        cur.ddate,
        cur.value - prev.value   AS value,                  -- V(d, k) - V(d - 3 months, k - 1)
        'derived'                AS method,
        cur.qtrs                 AS k                       -- the subtraction with fewer quarters is preferred
    FROM pool AS cur
    JOIN pool AS prev
      ON prev.ticker  = cur.ticker
     AND prev.concept = cur.concept
     AND prev.qtrs    = cur.qtrs - 1                        -- one quarter less...
     AND prev.ddate   = last_day(cur.ddate - INTERVAL 3 MONTH)::DATE   -- ...ending 3 months earlier
    WHERE cur.qtrs BETWEEN 2 AND 4
),
quarterly AS (                                            -- one figure per quarter: the direct one if it exists
    SELECT *
    FROM (SELECT * FROM direct UNION ALL SELECT * FROM derived)
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker, concept, ddate ORDER BY k) = 1
)
SELECT ticker, concept, 'flow' AS kind, ddate, value, method
FROM quarterly
UNION ALL                                                 -- balance sheet balances need no conversion
SELECT ticker, concept, 'balance' AS kind, ddate, value, 'balance' AS method
FROM stg_fact
WHERE statement = 'BS';


-- 4-quarter figures (fiscal year; for Amazon also "trailing twelve months").
-- Used in Q09 to estimate quarterly capex for years without quarterly data (2012-2014).
CREATE OR REPLACE TABLE core_fact_annual AS
SELECT ticker, concept, ddate, value, filed_date
FROM stg_fact
WHERE statement <> 'BS'
  AND qtrs = 4;

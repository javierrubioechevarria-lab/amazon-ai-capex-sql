-- =====================================================================================
-- 02_tag_discovery.sql  ·  What does each company call each concept?
-- =====================================================================================
-- WHAT THIS STEP DOES
--   In XBRL every figure carries a tag. The same concept (e.g. capex) is tagged
--   differently by company and by year: Amazon uses PaymentsToAcquireProductiveAssets,
--   Microsoft PaymentsToAcquirePropertyPlantAndEquipment, NVIDIA has used three different ones...
--   This query DISCOVERS which tags each company uses by reading the text the reader sees
--   (plabel) on each line of the financial statements. Its result was used to build
--   data/ref/ref_tag_map.csv (concept -> tag, with priority).
--
-- INPUT   : raw_pre (how each line is presented), q01_filings (to know the company)
-- OUTPUT  : q02_candidates -> candidate tags per company for capex and depreciation
--           q02_map_usage  -> for each tag in the map: in how many filings it appears and when
-- TECHNIQUES: multi-table JOIN, ILIKE (case-insensitive text search), COUNT(DISTINCT),
--           MIN/MAX of dates, LEFT JOIN to detect map tags that never appear
-- FINDINGS:
--   * Amazon changed both the tag and the DEFINITION of capex: until 2015 the old tag
--     was net of incentives; the new one is gross. The gross one is preferred.
--   * Microsoft's depreciation line is "Depreciation, amortization, and other": it includes
--     intangibles (Activision since Oct 2023) and other items. Alphabet, by contrast,
--     only reports depreciation of property and equipment. Declared limitation.
--   * Microsoft and Alphabet do not report finance-lease payments separately in the
--     cash flow statement (Alphabet includes them in "Repayments of debt").
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOCK 1 · q02_candidates: text search for the capex and depreciation lines
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q02_candidates AS
SELECT
    f.ticker,                                              -- company
    p.tag,                                                 -- XBRL tag used on that line
    p.version,                                             -- taxonomy: 'us-gaap/2024' or the adsh if it is a custom tag
    (p.version NOT LIKE 'us-gaap%')         AS is_custom,  -- TRUE if the company created the tag itself
    MIN(p.plabel)                           AS example_label,   -- one example of the text the reader sees
    COUNT(DISTINCT p.adsh)                  AS n_filings,       -- in how many filings it appears
    MIN(f.period_end)                       AS first_period,    -- first time
    MAX(f.period_end)                       AS last_period      -- last time
FROM raw_pre AS p                                          -- one row per line presented in a statement
JOIN q01_filings AS f                                      -- to know which company each filing belongs to
  ON f.adsh = p.adsh
WHERE f.form IN ('10-K', '10-Q')                           -- only the company's accounts (no 8-K or 11-K)
  AND p.stmt = 'CF'                                        -- only the cash flow statement
  AND (   p.plabel ILIKE '%property and equipment%'        -- ILIKE = case-insensitive LIKE
       OR p.plabel ILIKE '%property, plant%'
       OR p.plabel ILIKE '%productive assets%'
       OR p.plabel ILIKE '%depreciation%')
GROUP BY f.ticker, p.tag, p.version                        -- one row per company-tag-taxonomy
ORDER BY f.ticker, n_filings DESC;


-- -------------------------------------------------------------------------------------
-- BLOCK 2 · q02_map_usage: are the map's tags actually used?
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q02_map_usage AS
WITH used AS (                                             -- tags present in each company's accounts
    SELECT
        f.ticker,
        p.tag,
        COUNT(DISTINCT p.adsh)  AS n_filings,              -- filings in which it appears
        MIN(f.period_end)       AS first_period,
        MAX(f.period_end)       AS last_period
    FROM raw_pre AS p
    JOIN q01_filings AS f ON f.adsh = p.adsh
    WHERE f.form IN ('10-K', '10-Q')
    GROUP BY f.ticker, p.tag
)
SELECT
    m.concept,                                             -- economic concept (capex, revenue...)
    m.ticker,
    m.tag,
    CAST(m.priority AS INTEGER)   AS priority,             -- 1 = preferred tag
    m.statement,                                           -- statement it should appear in (IS, BS, CF)
    COALESCE(u.n_filings, 0)      AS n_filings,            -- 0 = map tag this company never used
    u.first_period,
    u.last_period,
    m.note                                                 -- reason for the choice
FROM ref_tag_map AS m
LEFT JOIN used AS u                                        -- LEFT: we also want to see the ones that never appear
  ON u.ticker = m.ticker
 AND u.tag    = m.tag
ORDER BY m.concept, m.ticker, priority;

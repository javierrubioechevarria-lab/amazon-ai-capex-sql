-- =====================================================================================
-- 13_amazon_case.sql  ·  The client's case: Amazon (AWS vs the rest, and the board's levers)
-- =====================================================================================
-- WHAT THIS STEP DOES
--   The client is Amazon's board. The four companies were measured first; Amazon came out as
--   the most exposed in all 8 robustness cases (Q12), so it is the case study (the other three are the comparison).
--   This answers what its board would ask:
--     A. How much of the investment is AWS (cloud and AI) and how much logistics? (10-K segment note)
--     B. How much profit has the useful-life policy moved? (figures declared by Amazon, not model)
--     C. What levers are left? Investment pace: how much cash it frees and how much the depreciation
--        wall falls under 5 different paces. (Amazon barely buys back shares: that lever does not exist.)
--     D. Is the AWS investment paying off? New AWS revenue per dollar invested 1 and 2 years earlier.
--     E. How much would revenue have to grow for the wall not to eat into profit?
--     F. How much capacity comes in through finance leases rather than purchases? (trend 2018-2025)
--     G. How is it paid for? Cash, free cash flow and debt at Q3 2026 (hand-entered from the earnings release).
--     H. How much of future investment is already signed? Commitments from Note 7 of the 2025 10-K.
--
-- DATA CUT-OFF: the pipeline (SEC zip) reaches Q2 2026. Q3 2026 is entered by hand in
-- ref_amzn_latest with its link, because it changes the thesis and the Q4 zip is not out until January.
--
-- SCOPE OF EACH FIGURE (do not mix)
--   [Amazon total] the depreciation wall and cash come from the consolidated model (Q09-Q10).
--   [AWS]          segment revenue, operating income, additions and depreciation come from the 10-K note.
--   [AWS attributed] the "AWS" part of the wall is the total wall times AWS's share of additions:
--                  it is an ATTRIBUTION, not a published figure.
--
-- INPUT   : ref_amzn_segments, ref_useful_life, mart_capex_series, mart_implied_life, mart_cash
-- OUTPUT  : mart_aws_segments, mart_amzn_life_changes, mart_amzn_levers,
--           mart_aws_incremental_return, mart_amzn_growth_needed, mart_amzn_finance_leases,
--           mart_amzn_latest_cash, mart_amzn_commitments
-- TECHNIQUES: conditional aggregation to go from long to wide, LAG by year, JOIN on a year extracted
--           from a date, scenario grid with VALUES, same cohort projection as Q10
-- DECLARED ASSUMPTIONS
--   * Annual segment data 2018-2025 (10-K); "additions" include leases and construction
--     not yet paid, which is why they do not match cash capex exactly.
--   * In the levers, operating cash flow stays at its trailing-12-month level.
--   * The part of the wall attributable to AWS is approximated with AWS's share of 2024-2025 additions.
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- A · mart_aws_segments: AWS vs the retail part (North America + International)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_aws_segments AS
WITH wide AS (                                                     -- from long to wide format, by year
    SELECT
        year,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'net_sales')                 AS aws_sales,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'operating_income')          AS aws_opinc,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'ppe_additions')             AS aws_additions,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'depreciation_amortization') AS aws_dep,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'ppe_net')                   AS aws_ppe,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'net_sales')        AS retail_sales,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'operating_income') AS retail_opinc,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'ppe_additions')    AS retail_additions,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'depreciation_amortization') AS retail_dep,
        SUM(value_musd) FILTER (WHERE metric = 'net_sales')                                     AS total_sales,
        SUM(value_musd) FILTER (WHERE metric = 'operating_income')                              AS total_opinc,
        SUM(value_musd) FILTER (WHERE metric = 'ppe_additions')                                 AS total_additions,  -- includes Corporate
        SUM(value_musd) FILTER (WHERE metric = 'depreciation_amortization')                     AS total_dep,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'finance_lease_additions')    AS aws_fl_additions,
        SUM(value_musd) FILTER (WHERE segment = 'RETAIL' AND metric = 'finance_lease_additions') AS retail_fl_additions
    FROM ref_amzn_segments
    GROUP BY year
)
SELECT
    *,
    aws_additions / total_additions                               AS aws_share_additions,  -- how much of the investment is AWS
    aws_sales / total_sales                                       AS aws_share_sales,
    aws_opinc / total_opinc                                       AS aws_share_opinc,      -- how much of operating income is AWS
    aws_opinc / aws_sales                                         AS aws_op_margin,
    aws_dep / aws_sales                                           AS aws_dep_to_sales,     -- how much of each dollar goes to depreciation
    aws_additions / aws_dep                                       AS aws_additions_to_dep, -- > 1: the asset base is growing
    aws_sales / ((aws_ppe + LAG(aws_ppe) OVER w) / 2)             AS aws_asset_turnover,   -- revenue per dollar installed
    aws_dep   / LAG(aws_dep)   OVER w - 1                         AS aws_dep_growth,
    aws_sales / LAG(aws_sales) OVER w - 1                         AS aws_sales_growth,
    retail_opinc / retail_sales                                   AS retail_op_margin,
    retail_additions / retail_dep                                 AS retail_additions_to_dep
FROM wide
WINDOW w AS (ORDER BY year)                                       -- the previous year
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- B · mart_amzn_life_changes: what Amazon says each useful-life change moved
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_amzn_life_changes AS
SELECT
    CAST(u.effective_date AS DATE)                                AS effective_date,
    u.asset_class,
    u.old_life_years::VARCHAR                                     AS old_life_years,
    u.new_life_years::VARCHAR                                     AS new_life_years,
    -u.stated_depreciation_change_usd / 1e6                       AS profit_effect_musd,   -- + = raises operating income
    -u.stated_depreciation_change_usd / 1e6 / a.total_opinc       AS pct_of_total_opinc,   -- over that year's operating income
    -u.stated_depreciation_change_usd / 1e6 / a.aws_opinc         AS pct_of_aws_opinc,     -- "mainly affects AWS"
    u.impact_note,
    u.source_url
FROM ref_useful_life AS u
JOIN mart_aws_segments AS a
  ON a.year = year(CAST(u.effective_date AS DATE))                -- the year it takes effect
WHERE u.ticker = 'AMZN'
ORDER BY effective_date;


-- -------------------------------------------------------------------------------------
-- C · mart_amzn_levers: the investment-pace lever (8 quarters)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_amzn_levers AS
WITH
lives AS (                                                        -- two useful-life assumptions
    SELECT lag_q, life_q, 'implied' AS life_case FROM mart_implied_life WHERE ticker = 'AMZN'
    UNION ALL
    SELECT 4, 24, 'common_lag1y_6y'                               -- the common assumption from Q10
),
pace AS (                                                         -- investment paces vs the current one
    SELECT * FROM (VALUES (0.00, 'stop'), (0.50, 'cut_50pct'), (0.75, 'cut_25pct'),
                          (1.00, 'flat'), (1.25, 'up_25pct'), (1.50, 'up_50pct'))
                 AS v(multiplier, pace_case)                      -- +25 %: ~ actual capex over the 12 months to Q3 2026
                                                                  -- +50 %: "meaningfully more" in 2027 (no figure: top of the range)
),
last AS (SELECT MAX(q_idx) AS last_idx FROM mart_capex_series WHERE ticker = 'AMZN'),
run_rate AS (                                                     -- average capex of the last 4 quarters
    SELECT AVG(s.capex) AS capex_q
    FROM mart_capex_series AS s, last AS l
    WHERE s.ticker = 'AMZN' AND s.q_idx > l.last_idx - 4
),
series AS (                                                       -- history + 8 future quarters per pace
    SELECT p.pace_case, s.q_idx, s.capex
    FROM mart_capex_series AS s CROSS JOIN pace AS p
    WHERE s.ticker = 'AMZN'
    UNION ALL
    SELECT p.pace_case, l.last_idx + h.h, p.multiplier * r.capex_q
    FROM pace AS p CROSS JOIN last AS l CROSS JOIN run_rate AS r
    CROSS JOIN range(1, 9) AS h(h)
),
proj AS (                                                         -- model depreciation from -3 to +8
    SELECT p.pace_case, v.life_case, h.h AS horizon,
           SUM(s.capex) / v.life_q AS dep_model
    FROM pace AS p
    CROSS JOIN lives AS v
    CROSS JOIN last AS l
    CROSS JOIN range(-3, 9) AS h(h)
    JOIN series AS s
      ON s.pace_case = p.pace_case
     AND s.q_idx BETWEEN l.last_idx + h.h - v.lag_q - v.life_q AND l.last_idx + h.h - v.lag_q - 1
    GROUP BY p.pace_case, v.life_case, v.life_q, h.h
    HAVING COUNT(s.capex) = v.life_q
),
agg AS (
    SELECT pace_case, life_case,
           SUM(dep_model) FILTER (WHERE horizon BETWEEN -3 AND 0) AS dep_last4,
           SUM(dep_model) FILTER (WHERE horizon BETWEEN  5 AND 8) AS dep_year2
    FROM proj
    GROUP BY pace_case, life_case
),
latest AS (                                                       -- snapshot of the last 12 months
    SELECT ocf_ttm, operating_income_ttm, capex_ttm
    FROM mart_cash WHERE ticker = 'AMZN'
    QUALIFY ROW_NUMBER() OVER (ORDER BY q_idx DESC) = 1
),
aws AS (                                                          -- AWS share of 2024-2025 additions
    SELECT SUM(aws_additions) / SUM(total_additions) AS aws_share,
           MAX(aws_opinc) FILTER (WHERE year = 2025) * 1e6 AS aws_opinc_2025
    FROM mart_aws_segments WHERE year IN (2024, 2025)
)
SELECT
    a.pace_case,
    p.multiplier,
    a.life_case,
    'Amazon total (model); AWS attributed by share of additions' AS scope,
    4 * p.multiplier * r.capex_q                                   AS capex_next_year,
    lt.ocf_ttm - 4 * p.multiplier * r.capex_q                      AS fcf_next_year,          -- constant operating cash flow
    4 * (1 - p.multiplier) * r.capex_q                             AS cash_freed_vs_flat,     -- cash freed per year
    a.dep_year2 - a.dep_last4                                      AS dep_increase_year2,
    (a.dep_year2 - a.dep_last4) / lt.operating_income_ttm          AS wall_pct_operating_income,
    (a.dep_year2 - a.dep_last4) * w.aws_share                      AS dep_increase_attrib_aws,
    (a.dep_year2 - a.dep_last4) * w.aws_share / w.aws_opinc_2025   AS wall_pct_aws_opinc_2025
FROM agg AS a
JOIN pace AS p USING (pace_case)
CROSS JOIN run_rate AS r
CROSS JOIN latest AS lt
CROSS JOIN aws AS w
ORDER BY a.life_case, p.multiplier;


-- -------------------------------------------------------------------------------------
-- D · mart_aws_incremental_return: how much new revenue does each dollar invested in AWS bring?
-- -------------------------------------------------------------------------------------
-- [AWS] New revenue in the year (revenue t - revenue t-1) divided by AWS asset additions
-- 1 and 2 years earlier. A data center takes time to fill up: that is why both lags are shown.
-- Reading: 0.5 = each dollar invested brought 50 cents of NEW annual revenue (not profit).
-- If it falls year after year while investment rises, the investment returns less (or has not matured yet).
CREATE OR REPLACE TABLE mart_aws_incremental_return AS
SELECT
    year,
    'AWS'                                                         AS scope,
    aws_sales,
    aws_sales - LAG(aws_sales, 1) OVER w_aws                          AS aws_new_sales,         -- new revenue in the year
    LAG(aws_additions, 1) OVER w_aws                                  AS aws_additions_lag1,    -- invested 1 year earlier
    LAG(aws_additions, 2) OVER w_aws                                  AS aws_additions_lag2,    -- invested 2 years earlier
    (aws_sales - LAG(aws_sales, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 1) OVER w_aws, 0)                 AS new_sales_per_capex_lag1,
    (aws_sales - LAG(aws_sales, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 2) OVER w_aws, 0)                 AS new_sales_per_capex_lag2,
    (aws_opinc - LAG(aws_opinc, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 1) OVER w_aws, 0)                 AS new_opinc_per_capex_lag1  -- new operating income
FROM mart_aws_segments
WINDOW w_aws AS (ORDER BY year)   -- different name: DuckDB does not allow repeating "w" in the same file
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- E · mart_amzn_growth_needed: revenue growth needed to absorb the wall
-- -------------------------------------------------------------------------------------
-- The Q10/Q13-C wall is GROSS: how much depreciation rises if everything else stays the same.
-- But revenue also grows. Question: how much new revenue is needed so that
-- operating income does not fall?
--   new revenue needed = depreciation increase / EBITDA margin
--   EBITDA margin      = (operating income + segment depreciation) / revenue   (year 2025)
-- STRONG ASSUMPTION: each new sale leaves the same EBITDA margin as the average (costs other than
-- depreciation grow in proportion to revenue). If the margin on new revenue is lower,
-- MORE growth is needed. Horizon: the wall compares year 2 with the last 12 months -> 2 years.
-- Three investment paces: flat, +25 % (~ actual capex at Q3 2026) and +50 % (top: "meaningfully
-- more" in 2027, no figure). Compared with actual 2025 growth and, for AWS, with growth over the
-- 12 months to Q3 2026 (hand-entered from ref_amzn_latest).
CREATE OR REPLACE TABLE mart_amzn_growth_needed AS
WITH base AS (                                                    -- 2025 snapshot, in millions of USD
    SELECT
        total_sales, total_opinc, total_dep,
        aws_sales, aws_opinc, aws_dep,
        (total_opinc + total_dep) / total_sales                   AS total_ebitda_margin,
        (aws_opinc + aws_dep) / aws_sales                         AS aws_ebitda_margin,
        total_sales / LAG(total_sales) OVER (ORDER BY year) - 1   AS total_growth_actual,
        aws_sales_growth                                          AS aws_growth_actual,
        year
    FROM mart_aws_segments
    QUALIFY year = 2025
),
ttm AS (                                                          -- growth over the 12 months to Q3 2026, AWS and total
    SELECT MAX(value_musd) FILTER (WHERE scope = 'AWS'   AND period_end = DATE '2026-09-30')
         / MAX(value_musd) FILTER (WHERE scope = 'AWS'   AND period_end = DATE '2025-09-30') - 1 AS aws_growth_ttm_q3_2026,
           MAX(value_musd) FILTER (WHERE scope = 'TOTAL' AND period_end = DATE '2026-09-30')
         / MAX(value_musd) FILTER (WHERE scope = 'TOTAL' AND period_end = DATE '2025-09-30') - 1 AS total_growth_ttm_q3_2026
    FROM ref_amzn_latest
    WHERE metric = 'net_sales' AND period_type = 'ttm'
),
wall AS (                                                         -- wall by pace and life (Q13-C), in millions
    SELECT pace_case, life_case,
           dep_increase_year2 / 1e6                               AS dep_increase_total,
           dep_increase_attrib_aws / 1e6                          AS dep_increase_aws
    FROM mart_amzn_levers
    WHERE pace_case IN ('flat', 'up_25pct', 'up_50pct')
),
scoped AS (                                                       -- one row per scope: total and AWS
    SELECT w.pace_case, w.life_case, 'Amazon total' AS scope,
           w.dep_increase_total AS dep_increase, b.total_ebitda_margin AS ebitda_margin,
           b.total_sales AS sales_2025, b.total_growth_actual AS growth_actual_2025,
           t.total_growth_ttm_q3_2026 AS growth_actual_ttm_q3_2026
    FROM wall AS w CROSS JOIN base AS b CROSS JOIN ttm AS t
    UNION ALL
    SELECT w.pace_case, w.life_case, 'AWS attributed',
           w.dep_increase_aws, b.aws_ebitda_margin,
           b.aws_sales, b.aws_growth_actual, t.aws_growth_ttm_q3_2026
    FROM wall AS w CROSS JOIN base AS b CROSS JOIN ttm AS t
)
SELECT
    pace_case,
    life_case,
    scope,
    dep_increase                                                  AS dep_increase_musd,
    ebitda_margin,
    dep_increase / ebitda_margin                                  AS new_sales_needed_musd,
    dep_increase / ebitda_margin / sales_2025                     AS growth_needed_2y,      -- cumulative over 2 years
    POWER(1 + dep_increase / ebitda_margin / sales_2025, 0.5) - 1 AS growth_needed_per_year, -- annualized
    growth_actual_2025,
    growth_actual_ttm_q3_2026,
    COALESCE(growth_actual_ttm_q3_2026, growth_actual_2025)
      - (POWER(1 + dep_increase / ebitda_margin / sales_2025, 0.5) - 1) AS headroom_latest   -- headroom against the latest figure
FROM scoped
ORDER BY scope, pace_case, life_case;


-- -------------------------------------------------------------------------------------
-- F · mart_amzn_finance_leases: capacity coming in through finance leases
-- -------------------------------------------------------------------------------------
-- [AWS] and [retail] The 10-K asset additions INCLUDE what comes in through finance
-- leases (footnote to the segment table). This table shows which part is leased.
-- Why it matters: cash capex does NOT include that capacity (no money leaves on day one; it is paid
-- later as principal, in financing). If the leased part falls, cash capex captures almost
-- all the investment and year-to-year comparison is cleaner; if it rises, cash capex
-- understates it. That is why the Q06 "adjusted capex" (with principal) is only a proxy.
CREATE OR REPLACE TABLE mart_amzn_finance_leases AS
SELECT
    year,
    aws_additions,
    aws_fl_additions,
    aws_fl_additions / NULLIF(aws_additions, 0)                   AS aws_fl_share_additions,
    retail_additions,
    retail_fl_additions,
    retail_fl_additions / NULLIF(retail_additions, 0)             AS retail_fl_share_additions
FROM mart_aws_segments
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- G · mart_amzn_latest_cash: how the investment is paid for (12 months to Q3 2026)
-- -------------------------------------------------------------------------------------
-- [Amazon total] Hand-entered from the Q3 2026 earnings release (ref_amzn_latest).
-- Two capex definitions, always labelled:
--   gross = purchases of property and equipment (the one the pipeline uses in Q06)
--   net   = purchases minus proceeds from sales of property and equipment and incentives (the one Amazon uses in its free cash flow)
-- Financing: 12-month net debt issuance and change in cash + marketable securities.
CREATE OR REPLACE TABLE mart_amzn_latest_cash AS
WITH v AS (                                                       -- one column per figure
    SELECT
        MAX(value_musd) FILTER (WHERE metric = 'operating_cash_flow' AND period_end = DATE '2026-09-30') AS ocf_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'capex_gross'   AND period_type = 'ttm' AND period_end = DATE '2026-09-30') AS capex_gross_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'capex_proceeds_incentives' AND period_end = DATE '2026-09-30') AS proceeds_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'free_cash_flow_amazon_def' AND period_end = DATE '2026-09-30') AS fcf_amazon_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'free_cash_flow_amazon_def' AND period_end = DATE '2025-09-30') AS fcf_amazon_ttm_prev,
        SUM(value_musd) FILTER (WHERE metric IN ('proceeds_long_term_debt', 'repayments_long_term_debt',
                                                 'proceeds_short_term_debt', 'repayments_short_term_debt')) AS net_debt_issued_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'long_term_debt' AND period_end = DATE '2025-12-31') AS ltd_dec_2025,
        MAX(value_musd) FILTER (WHERE metric = 'long_term_debt' AND period_end = DATE '2026-09-30') AS ltd_sep_2026,
        MAX(value_musd) FILTER (WHERE metric = 'cash_and_marketable_securities' AND period_end = DATE '2025-12-31') AS cash_dec_2025,
        MAX(value_musd) FILTER (WHERE metric = 'cash_and_marketable_securities' AND period_end = DATE '2026-09-30') AS cash_sep_2026
    FROM ref_amzn_latest
    WHERE scope = 'TOTAL'
),
q2 AS (                                                           -- the same pipeline figure at Q2 2026
    SELECT cash_coverage AS cash_coverage_q2_2026_pipeline, fcf_ttm / 1e6 AS fcf_gross_q2_2026_pipeline
    FROM mart_cash WHERE ticker = 'AMZN'
    QUALIFY ROW_NUMBER() OVER (ORDER BY q_idx DESC) = 1
)
SELECT
    'Amazon total, 12 months to Q3 2026 (hand-entered)'                   AS scope,
    v.ocf_ttm,
    v.capex_gross_ttm,
    v.capex_gross_ttm - v.proceeds_ttm                            AS capex_net_ttm,
    v.capex_gross_ttm / v.ocf_ttm                                 AS cash_coverage_gross,     -- like the pipeline
    (v.capex_gross_ttm - v.proceeds_ttm) / v.ocf_ttm              AS cash_coverage_net,       -- like Amazon
    q2.cash_coverage_q2_2026_pipeline,
    v.ocf_ttm - v.capex_gross_ttm                                 AS fcf_gross_def,
    v.fcf_amazon_ttm                                              AS fcf_amazon_def,
    v.fcf_amazon_ttm_prev,
    q2.fcf_gross_q2_2026_pipeline,
    v.net_debt_issued_ttm,
    v.ltd_dec_2025,
    v.ltd_sep_2026,
    v.ltd_sep_2026 - v.ltd_dec_2025                               AS ltd_change_9m,
    v.cash_sep_2026 - v.cash_dec_2025                             AS cash_change_9m
FROM v CROSS JOIN q2;


-- -------------------------------------------------------------------------------------
-- H · mart_amzn_commitments: how much of future spending is already signed?
-- -------------------------------------------------------------------------------------
-- A brake cannot undo what has been signed. Note 7 of the 2025 10-K gives the commitments not yet
-- on the balance sheet: signed leases that have not commenced, purchase obligations
-- (they include digital content, energy, equipment and software: NOT all of it is AI capacity) and others.
-- They are compared with one year of capex to see which part of spending would be "locked in".
-- LIMIT: snapshot at 31-12-2025; construction already under way cannot be stopped at no cost either, even though it is not
-- a contract. It is a lower bound of what is committed, not the exact figure.
CREATE OR REPLACE TABLE mart_amzn_commitments AS
WITH c AS (
    SELECT commitment, y2026, y2027, total
    FROM ref_amzn_commitments
    WHERE commitment <> 'total_commitments_all_rows'
),
capex AS (                                                        -- gross capex, 12 months to Q3 2026
    SELECT capex_gross_ttm FROM mart_amzn_latest_cash
)
SELECT
    c.commitment,
    c.y2026,
    c.y2027,
    c.total,
    c.y2027 / x.capex_gross_ttm                                   AS y2027_pct_of_capex_ttm
FROM c CROSS JOIN capex AS x
UNION ALL
SELECT 'TOTAL off-balance', SUM(c.y2026), SUM(c.y2027), SUM(c.total),
       SUM(c.y2027) / MAX(x.capex_gross_ttm)
FROM c CROSS JOIN capex AS x
ORDER BY total;

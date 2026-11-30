-- c05 · No gaps in the key concepts between 2015Q1 and 2026Q2 for the 6 companies.
-- Returns each missing company-quarter-concept. Must return 0 rows.
WITH quarters AS (
    SELECT date_trunc('quarter', g.m)::DATE AS cal_q
    FROM generate_series(TIMESTAMP '2015-01-01', TIMESTAMP '2026-04-01', INTERVAL 3 MONTH) AS g(m)
),
tickers AS (SELECT DISTINCT ticker FROM ref_company),
needed AS (
    SELECT t.ticker, q.cal_q, c.concept
    FROM tickers AS t
    CROSS JOIN quarters AS q
    CROSS JOIN (VALUES ('revenue'), ('operating_income'), ('operating_cash_flow'),
                       ('capex'), ('depreciation_amortization'), ('ppe_net')) AS c(concept)
)
SELECT n.*
FROM needed AS n
LEFT JOIN core_fact_q_long AS f
  ON f.ticker = n.ticker AND f.cal_q = n.cal_q AND f.concept = n.concept
WHERE f.value IS NULL;

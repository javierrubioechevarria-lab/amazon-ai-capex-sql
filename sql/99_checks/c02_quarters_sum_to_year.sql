-- c02 · The 4 quarters computed in Q04 add up to the reported annual figure (1 % tolerance).
-- The 5 key concepts are checked from fiscal years ending in 2018.
-- Before 2018 there are known differences, explained in docs/decision_log.md
-- (Microsoft's restatement for ASC 606 in 2016; change in Amazon's capex definition in 2016-2017).
-- Returns the rows that do not match. Must return 0 rows.
WITH annual AS (
    SELECT ticker, concept, ddate, value
    FROM core_fact_annual
    WHERE concept IN ('revenue', 'operating_income', 'operating_cash_flow', 'capex', 'depreciation_amortization')
      AND ddate >= DATE '2018-01-01'
),
summed AS (
    SELECT a.ticker, a.concept, a.ddate, a.value AS annual_value,
           SUM(q.value) AS quarters_sum, COUNT(q.value) AS n_q
    FROM annual AS a
    JOIN core_fact_fq AS q
      ON q.ticker = a.ticker
     AND q.concept = a.concept
     AND q.ddate IN (a.ddate,
                     last_day(a.ddate - INTERVAL 3 MONTH)::DATE,
                     last_day(a.ddate - INTERVAL 6 MONTH)::DATE,
                     last_day(a.ddate - INTERVAL 9 MONTH)::DATE)   -- the 4 quarters that make up the year
    GROUP BY a.ticker, a.concept, a.ddate, a.value
)
SELECT *, quarters_sum / annual_value - 1 AS pct_diff
FROM summed
WHERE n_q = 4
  AND ABS(quarters_sum - annual_value) > 0.01 * ABS(annual_value);

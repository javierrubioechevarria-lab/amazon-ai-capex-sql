-- c04 · Reasonable signs since 2015: quarterly revenue, capex and depreciation are not negative.
-- A negative value usually reveals an error when subtracting year-to-date figures (Q04). Must return 0 rows.
SELECT ticker, cal_q, revenue, capex, depreciation_amortization
FROM core_fact_q
WHERE cal_q >= DATE '2015-01-01'
  AND (revenue < 0 OR capex < 0 OR depreciation_amortization < 0);

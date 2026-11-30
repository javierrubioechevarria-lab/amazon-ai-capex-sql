-- c04 · Signos razonables desde 2015: ingresos, capex y amortización trimestrales no negativos.
-- Un negativo suele delatar un error al restar acumulados (Q04). Debe dar 0 filas.
SELECT ticker, cal_q, revenue, capex, depreciation_amortization
FROM core_fact_q
WHERE cal_q >= DATE '2015-01-01'
  AND (revenue < 0 OR capex < 0 OR depreciation_amortization < 0);

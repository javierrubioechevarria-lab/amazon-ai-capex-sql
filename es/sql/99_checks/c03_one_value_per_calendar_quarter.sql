-- c03 · Una sola cifra por empresa, concepto y trimestre natural tras la calendarización (Q05).
-- Debe dar 0 filas.
SELECT ticker, concept, cal_q, COUNT(*) AS n
FROM core_fact_q_long
GROUP BY ticker, concept, cal_q
HAVING COUNT(*) > 1;

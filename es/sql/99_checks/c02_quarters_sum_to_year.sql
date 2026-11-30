-- c02 · Los 4 trimestres calculados en Q04 suman la cifra anual publicada (tolerancia 1 %).
-- Se comprueban los 5 conceptos clave desde los años fiscales que acaban en 2018.
-- Antes de 2018 hay diferencias conocidas y explicadas en docs/decision_log.md
-- (reexpresión de Microsoft por la norma ASC 606 en 2016; cambio de definición del capex de Amazon en 2016-2017).
-- Devuelve las filas que no cuadran. Debe dar 0 filas.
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
                     last_day(a.ddate - INTERVAL 9 MONTH)::DATE)   -- los 4 trimestres que componen el año
    GROUP BY a.ticker, a.concept, a.ddate, a.value
)
SELECT *, quarters_sum / annual_value - 1 AS pct_diff
FROM summed
WHERE n_q = 4
  AND ABS(quarters_sum - annual_value) > 0.01 * ABS(annual_value);

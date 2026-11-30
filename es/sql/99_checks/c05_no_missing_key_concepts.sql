-- c05 · Ningún hueco en los conceptos clave entre 2015T1 y 2026T2 para las 6 empresas.
-- Devuelve empresa-trimestre-concepto que falta. Debe dar 0 filas.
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

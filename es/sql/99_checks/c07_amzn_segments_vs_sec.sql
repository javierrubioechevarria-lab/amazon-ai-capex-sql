-- c07 · La tabla de segmentos de Amazon (a mano, desde los 10-K) cuadra con los datos de la SEC.
-- La suma de ventas de los tres segmentos debe coincidir con los ingresos anuales del pipeline (tolerancia 0,5 %).
-- Si falla, hay un error al copiar la nota de segmentos. Debe dar 0 filas.
WITH seg AS (
    SELECT year, SUM(value_musd) * 1e6 AS sales_segments
    FROM ref_amzn_segments
    WHERE metric = 'net_sales'
    GROUP BY year
),
sec AS (
    SELECT year(ddate) AS year, value AS revenue_sec
    FROM core_fact_annual
    WHERE ticker = 'AMZN' AND concept = 'revenue' AND month(ddate) = 12
)
SELECT seg.year, seg.sales_segments, sec.revenue_sec, seg.sales_segments / sec.revenue_sec - 1 AS pct_diff
FROM seg
JOIN sec USING (year)
WHERE ABS(seg.sales_segments / sec.revenue_sec - 1) > 0.005;

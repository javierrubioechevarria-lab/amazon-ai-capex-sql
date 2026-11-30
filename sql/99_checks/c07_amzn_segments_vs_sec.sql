-- c07 · Amazon's segment table (by hand, from the 10-Ks) matches the SEC data.
-- Sales of the three segments must add up to the pipeline's annual revenue (0.5 % tolerance).
-- If it fails, the segment note was copied wrongly. Must return 0 rows.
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

-- c03 · A single figure per company, concept and calendar quarter after calendarization (Q05).
-- Must return 0 rows.
SELECT ticker, concept, cal_q, COUNT(*) AS n
FROM core_fact_q_long
GROUP BY ticker, concept, cal_q
HAVING COUNT(*) > 1;

-- c01 · No duplicated figure after the Q03 cleaning.
-- Returns the keys (company, concept, date, duration) that appear more than once. Must return 0 rows.
SELECT ticker, concept, ddate, qtrs, COUNT(*) AS n
FROM stg_fact
GROUP BY ticker, concept, ddate, qtrs
HAVING COUNT(*) > 1;

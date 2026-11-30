-- c01 · Ninguna cifra duplicada tras la limpieza de Q03.
-- Devuelve las claves (empresa, concepto, fecha, duración) que aparecen más de una vez. Debe dar 0 filas.
SELECT ticker, concept, ddate, qtrs, COUNT(*) AS n
FROM stg_fact
GROUP BY ticker, concept, ddate, qtrs
HAVING COUNT(*) > 1;

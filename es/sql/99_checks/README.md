# Comprobaciones

Un archivo .sql por comprobación. Cada archivo es un único SELECT que devuelve las filas que incumplen una regla.
Una comprobación pasa cuando devuelve 0 filas. `python python/run_all.py` las ejecuta todas.

- c01_no_duplicate_facts.sql: ninguna cifra duplicada tras la limpieza de Q03.
- c02_quarters_sum_to_year.sql: los 4 trimestres de Q04 suman la cifra anual publicada (tolerancia 1 %).
- c03_one_value_per_calendar_quarter.sql: una cifra por empresa, concepto y trimestre natural (Q05).
- c04_signs.sql: ingresos, capex y amortización trimestrales no negativos desde 2015.
- c05_no_missing_key_concepts.sql: sin huecos en los conceptos clave entre 2015T1 y 2026T2.
- c06_price_returns_range.sql: ninguna variación diaria del precio superior al 40 % (splits ajustados).
- c07_amzn_segments_vs_sec.sql: las ventas por segmento de Amazon, copiadas a mano, cuadran con los ingresos anuales de la SEC (tolerancia 0,5 %).

Nota: esta carpeta `es/` es la copia en español para estudiar. El código que se ejecuta es el de `sql/` y `python/` (comentarios en inglés); los dos son idénticos salvo los comentarios.

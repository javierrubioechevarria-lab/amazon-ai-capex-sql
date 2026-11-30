-- c06 · Precios bien ajustados: ninguna variación diaria superior al 40 %.
-- Un split sin ajustar (NVIDIA 2021 y 2024, Amazon y Alphabet 2022) daría un salto enorme. Debe dar 0 filas.
SELECT ticker, "date", adj_close, prev_close, adj_close / prev_close - 1 AS daily_return
FROM (
    SELECT ticker, "date", adj_close,
           LAG(adj_close) OVER (PARTITION BY ticker ORDER BY "date") AS prev_close
    FROM raw_prices
)
WHERE ABS(adj_close / prev_close - 1) > 0.40;

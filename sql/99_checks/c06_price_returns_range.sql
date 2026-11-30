-- c06 · Properly adjusted prices: no daily change above 40 %.
-- An unadjusted split (NVIDIA 2021 and 2024, Amazon and Alphabet 2022) would cause a huge jump. Must return 0 rows.
SELECT ticker, "date", adj_close, prev_close, adj_close / prev_close - 1 AS daily_return
FROM (
    SELECT ticker, "date", adj_close,
           LAG(adj_close) OVER (PARTITION BY ticker ORDER BY "date") AS prev_close
    FROM raw_prices
)
WHERE ABS(adj_close / prev_close - 1) > 0.40;

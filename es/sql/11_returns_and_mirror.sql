-- =====================================================================================
-- 11_returns_and_mirror.sql  ·  H4 y H5: ¿llega el retorno? ¿sigue NVIDIA al capex?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   H4 (retorno): si la inversión funciona, debería traer ingresos nuevos con cierto retraso.
--     D1 asset_turnover          ingresos TTM / inmovilizado neto medio (dólares de venta por dólar instalado)
--     D2 incr_rev_per_capex_lagK aumento interanual de ingresos TTM / capex TTM de hace K trimestres
--                                (K = 4, 8, 12). "Cada dólar invertido hace K trimestres, ¿cuánta venta
--                                anual nueva trae hoy?". Se prueban tres retrasos porque el resultado
--                                depende mucho de cuál se elija.
--     D3 operating_margin
--   H5 (espejo): el capex de los cuatro grandes es, en buena parte, ingreso de NVIDIA.
--     E1 correlación entre el capex agregado de los 4 y los ingresos de NVIDIA con desfase k (-4 a +4
--        trimestres; negativo = NVIDIA va por delante: factura antes de que el cliente pague), en
--        niveles y en crecimientos. Dos series que crecen siempre correlan en
--        niveles (correlación espuria): la de crecimientos es la que vale.
--     E2 días de cobro de NVIDIA (cuentas a cobrar / ingresos trimestrales x 91) y días de
--        inventario aproximados (inventario / ingresos x 91; sin coste de ventas, es una aproximación).
--
-- ENTRADA : mart_cash, core_fact_q
-- SALIDA  : mart_returns, mart_nvda_series, mart_nvda_mirror
-- TÉCNICAS: varios self-joins con desfases distintos, CORR() agregado, CROSS JOIN de desfases
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOQUE 1 · mart_returns (H4)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_returns AS
WITH b AS (                                                        -- TTM + inmovilizado al cierre
    SELECT c.*, q.ppe_net
    FROM mart_cash AS c
    JOIN core_fact_q AS q USING (ticker, q_idx)
)
SELECT
    t.ticker,
    t.cal_q,
    t.q_idx,
    t.revenue_ttm,
    t.revenue_ttm - p4.revenue_ttm                                   AS revenue_increase_yoy,
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p4.capex_ttm, 0)       AS incr_rev_per_capex_lag4,   -- D2, K = 4
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p8.capex_ttm, 0)       AS incr_rev_per_capex_lag8,   -- D2, K = 8
    (t.revenue_ttm - p4.revenue_ttm) / NULLIF(p12.capex_ttm, 0)      AS incr_rev_per_capex_lag12,  -- D2, K = 12
    (t.operating_income_ttm - p4.operating_income_ttm)
        / NULLIF(p8.capex_ttm, 0)                                    AS incr_opinc_per_capex_lag8, -- versión beneficio
    t.revenue_ttm / NULLIF((t.ppe_net + p4.ppe_net) / 2, 0)          AS asset_turnover,            -- D1
    t.operating_income_ttm / NULLIF(t.revenue_ttm, 0)                AS operating_margin           -- D3
FROM b AS t
LEFT JOIN b AS p4  ON p4.ticker  = t.ticker AND p4.q_idx  = t.q_idx - 4     -- hace 1 año
LEFT JOIN b AS p8  ON p8.ticker  = t.ticker AND p8.q_idx  = t.q_idx - 8     -- hace 2 años
LEFT JOIN b AS p12 ON p12.ticker = t.ticker AND p12.q_idx = t.q_idx - 12    -- hace 3 años
ORDER BY t.ticker, t.cal_q;


-- -------------------------------------------------------------------------------------
-- BLOQUE 2 · mart_nvda_series: capex de los 4 grandes frente a NVIDIA (H5)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_nvda_series AS
WITH
spenders AS (                                                      -- capex agregado por trimestre natural
    SELECT q_idx, cal_q, SUM(capex) AS capex_big4
    FROM core_fact_q
    WHERE ticker IN ('AMZN', 'GOOGL', 'META', 'MSFT')
      AND capex IS NOT NULL
    GROUP BY q_idx, cal_q
    HAVING COUNT(*) = 4                                            -- solo si están las 4
),
nvda AS (
    SELECT q_idx, revenue AS nvda_revenue, accounts_receivable, inventory
    FROM core_fact_q
    WHERE ticker = 'NVDA' AND revenue IS NOT NULL
)
SELECT
    s.q_idx,
    s.cal_q,
    s.capex_big4,
    s.capex_big4 / NULLIF(s4.capex_big4, 0) - 1                    AS capex_big4_yoy,
    n.nvda_revenue,
    n.nvda_revenue / NULLIF(n4.nvda_revenue, 0) - 1                AS nvda_revenue_yoy,
    n.accounts_receivable / NULLIF(n.nvda_revenue, 0) * 91         AS nvda_days_receivable,  -- E2
    n.inventory / NULLIF(n.nvda_revenue, 0) * 91                   AS nvda_days_inventory_proxy
FROM spenders AS s
LEFT JOIN spenders AS s4 ON s4.q_idx = s.q_idx - 4                 -- el mismo trimestre un año antes
LEFT JOIN nvda     AS n  ON n.q_idx  = s.q_idx
LEFT JOIN nvda     AS n4 ON n4.q_idx = s.q_idx - 4
ORDER BY s.q_idx;


-- -------------------------------------------------------------------------------------
-- BLOQUE 3 · mart_nvda_mirror: correlación con desfase k (E1)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_nvda_mirror AS
SELECT
    k.lag_q,                                                       -- NVIDIA k trimestres después del capex
    COUNT(*)                                                       AS n_pairs,
    CORR(c.capex_big4, n.nvda_revenue)                             AS corr_levels,   -- engaña: ambas suben
    CORR(c.capex_big4_yoy, n.nvda_revenue_yoy)                     AS corr_growth    -- la que interesa
FROM mart_nvda_series AS c
CROSS JOIN range(-4, 5) AS k(lag_q)                                -- desfases -4..+4 (negativo: NVIDIA va por delante)
JOIN mart_nvda_series AS n
  ON n.q_idx = c.q_idx + k.lag_q                                   -- ingresos de NVIDIA k trimestres después
WHERE c.cal_q >= DATE '2016-01-01'
  AND c.capex_big4_yoy IS NOT NULL
  AND n.nvda_revenue_yoy IS NOT NULL
GROUP BY k.lag_q
ORDER BY k.lag_q;

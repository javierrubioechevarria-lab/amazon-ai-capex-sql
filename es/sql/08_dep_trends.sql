-- =====================================================================================
-- 08_dep_trends.sql  ·  H2a: ¿crece la amortización más que los ingresos?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Primera prueba del núcleo del proyecto. El capex de hoy se convierte en amortización
--   durante los próximos años. Si la amortización crece más deprisa que los ingresos, el
--   margen operativo se estrecha aunque el negocio crezca.
--
-- MÉTRICAS
--   B1 dep_to_capex        amortización / capex (TTM). < 1 = la base de activos crece y la
--                          amortización futura subirá. Cuanto más bajo, más "factura pendiente".
--   B2 dep_yoy, revenue_yoy y su diferencia (dep_minus_revenue_growth)
--      dep_to_revenue      amortización / ingresos: cuánto de cada dólar de venta se va en amortizar
--   Marca de cambio de política: el trimestre en que la empresa cambió la vida útil de sus
--   servidores (data/ref/ref_useful_life.csv). Si la amortización frena justo después de
--   alargar la vida útil, es la primera prueba de que el beneficio depende de una decisión contable.
--
-- ENTRADA : mart_cash, ref_useful_life
-- SALIDA  : mart_dep_trends
-- TÉCNICAS: self-join para el interanual, LEFT JOIN por rango de fechas, STRING_AGG
-- =====================================================================================

CREATE OR REPLACE TABLE mart_dep_trends AS
WITH base AS (
    SELECT
        c.ticker,
        c.cal_q,
        c.q_idx,
        c.dep_ttm,
        c.capex_ttm,
        c.revenue_ttm,
        c.operating_income_ttm,
        c.revenue_yoy,
        c.dep_ttm / NULLIF(c.capex_ttm, 0)                          AS dep_to_capex,     -- B1
        c.dep_ttm / NULLIF(c.revenue_ttm, 0)                        AS dep_to_revenue,
        c.operating_income_ttm / NULLIF(c.revenue_ttm, 0)           AS operating_margin,
        c.dep_ttm / NULLIF(p.dep_ttm, 0) - 1                        AS dep_yoy           -- B2
    FROM mart_cash AS c
    LEFT JOIN mart_cash AS p                                         -- el mismo trimestre un año antes
      ON p.ticker = c.ticker
     AND p.q_idx  = c.q_idx - 4
),
policy AS (                                                         -- cambios de vida útil por trimestre natural
    SELECT
        b.ticker,
        b.cal_q,
        STRING_AGG(u.asset_class::VARCHAR || ': ' || u.old_life_years::VARCHAR || ' -> ' || u.new_life_years::VARCHAR || ' años',
                   '; ')                                             AS useful_life_change
    FROM base AS b
    JOIN ref_useful_life AS u
      ON u.ticker = b.ticker
     AND CAST(u.effective_date AS DATE) >= b.cal_q                                 -- la fecha de efecto cae dentro
     AND CAST(u.effective_date AS DATE) <  b.cal_q + INTERVAL 3 MONTH              -- del trimestre natural
    GROUP BY b.ticker, b.cal_q
)
SELECT
    b.*,
    b.dep_yoy - b.revenue_yoy                                        AS dep_minus_revenue_growth, -- > 0: presión de margen
    p.useful_life_change                                             -- NULL salvo en los trimestres con cambio
FROM base AS b
LEFT JOIN policy AS p
  ON p.ticker = b.ticker
 AND p.cal_q  = b.cal_q
ORDER BY b.ticker, b.cal_q;

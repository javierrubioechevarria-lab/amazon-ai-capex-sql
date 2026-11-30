-- =====================================================================================
-- 06_cash_coverage.sql  ·  H1: ¿se paga la inversión con la caja que genera el negocio?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Hipótesis H1: el capex ya supera (o se acerca a) el flujo de caja operativo.
--   Se calculan, para cada empresa y trimestre, las métricas A1-A6 en "últimos 12 meses"
--   (TTM = suma de los 4 últimos trimestres), que eliminan la estacionalidad (p. ej. el
--   cuarto trimestre de Amazon) y permiten comparar trimestre a trimestre.
--
-- MÉTRICAS
--   A1 capex_ttm                    capex de los últimos 12 meses
--   A2 capex_intensity              capex / ingresos
--   A3 cash_coverage                capex / flujo de caja operativo  (>100 % = no se autofinancia)
--      cash_coverage_adj            (capex + principal de arrendamientos financieros) / flujo operativo
--                                   (solo AMZN, META y NVDA lo publican aparte: ver Q02)
--                                   LIMITACIÓN: el principal es deuda que se DEVUELVE de altas antiguas,
--                                   no la capacidad NUEVA que entra por arrendamiento. Es un proxy de
--                                   salida de caja, no de inversión. Para Amazon, la inversión nueva por
--                                   arrendamiento está en ref_amzn_segments (finance_lease_additions, Q13).
--      cash_coverage_ex_sbc         capex / (flujo operativo - remuneración en acciones)
--                                   La remuneración en acciones (SBC) es un gasto real que no sale en
--                                   caja: se suma de vuelta en el flujo operativo. Si la empresa recompra
--                                   acciones para no diluir, ese coste reaparece como recompra. Quitarla
--                                   da una cobertura "como si pagara a sus empleados en efectivo".
--   A4 fcf_ttm                      flujo operativo - capex
--      fcf_after_sbc_ttm            FCF - remuneración en acciones (lectura conservadora)
--   A5 fcf_after_shareholders_ttm   FCF - recompras - dividendos (si < 0: deuda o caja acumulada)
--   A6 net_cash                     caja + inversiones a corto - deuda (saldo al cierre)
--   Crecimientos interanuales del capex, los ingresos y el flujo operativo.
--
-- ENTRADA : core_fact_q
-- SALIDA  : mart_cash -> una fila por empresa y trimestre con 4 trimestres completos
-- TÉCNICAS: ventanas con RANGE sobre un índice entero (robusto a huecos), WINDOW con nombre,
--           COUNT() OVER para exigir 4 trimestres, self-join para el interanual, NULLIF
-- =====================================================================================

CREATE OR REPLACE TABLE mart_cash AS
WITH ttm AS (
    SELECT
        ticker,
        cal_q,
        q_idx,
        SUM(revenue)                             OVER w AS revenue_ttm,       -- suma de 4 trimestres
        COUNT(revenue)                           OVER w AS n_q_revenue,       -- cuántos trimestres hay de verdad
        SUM(operating_income)                    OVER w AS operating_income_ttm,
        SUM(operating_cash_flow)                 OVER w AS ocf_ttm,
        COUNT(operating_cash_flow)               OVER w AS n_q_ocf,
        SUM(capex)                               OVER w AS capex_ttm,
        COUNT(capex)                             OVER w AS n_q_capex,
        SUM(depreciation_amortization)           OVER w AS dep_ttm,
        SUM(stock_based_comp)                    OVER w AS sbc_ttm,           -- remuneración en acciones 12 meses
        COUNT(stock_based_comp)                  OVER w AS n_q_sbc,
        SUM(COALESCE(buybacks, 0))               OVER w AS buybacks_ttm,      -- sin dato = no hubo recompras
        SUM(COALESCE(dividends, 0))              OVER w AS dividends_ttm,     -- sin dato = no pagó dividendo
        SUM(COALESCE(finance_lease_principal,0)) OVER w AS finance_lease_ttm,
        cash
          + COALESCE(short_term_investments, 0)
          - COALESCE(debt_noncurrent, 0)
          - COALESCE(debt_current, 0)
          - COALESCE(commercial_paper, 0)               AS net_cash           -- saldo, no se suma en 12 meses
    FROM core_fact_q
    WINDOW w AS (                                                             -- ventana con nombre, reutilizada
        PARTITION BY ticker                                                   -- cada empresa por separado
        ORDER BY q_idx                                                        -- en orden temporal
        RANGE BETWEEN 3 PRECEDING AND CURRENT ROW                             -- RANGE: 3 trimestres de calendario
    )                                                                         -- atrás (si falta uno, no coge otro)
)
SELECT
    t.ticker,
    t.cal_q,
    t.q_idx,
    t.revenue_ttm,
    t.operating_income_ttm,
    t.ocf_ttm,
    t.capex_ttm,                                                              -- A1
    t.dep_ttm,
    CASE WHEN t.n_q_sbc = 4 THEN t.sbc_ttm END             AS sbc_ttm,                 -- NULL si falta algún trimestre
    t.buybacks_ttm,
    t.dividends_ttm,
    t.finance_lease_ttm,
    t.ticker IN ('AMZN', 'META', 'NVDA')                    AS finance_lease_reported, -- ¿lo publica aparte?
    t.capex_ttm / NULLIF(t.revenue_ttm, 0)                 AS capex_intensity,         -- A2
    t.capex_ttm / NULLIF(t.ocf_ttm, 0)                     AS cash_coverage,           -- A3
    (t.capex_ttm + t.finance_lease_ttm)
        / NULLIF(t.ocf_ttm, 0)                             AS cash_coverage_adj,       -- A3 ajustado
    t.ocf_ttm - t.capex_ttm                                AS fcf_ttm,                 -- A4
    t.ocf_ttm - t.capex_ttm - t.finance_lease_ttm          AS fcf_adj_ttm,             -- A4 ajustado
    CASE WHEN t.n_q_sbc = 4
         THEN t.ocf_ttm - t.capex_ttm - t.sbc_ttm END      AS fcf_after_sbc_ttm,       -- A4 sin SBC
    CASE WHEN t.n_q_sbc = 4
         THEN t.capex_ttm / NULLIF(t.ocf_ttm - t.sbc_ttm, 0)
    END                                                    AS cash_coverage_ex_sbc,    -- A3 sin SBC
    CASE WHEN t.n_q_sbc = 4
         THEN t.sbc_ttm / NULLIF(t.revenue_ttm, 0) END     AS sbc_pct_revenue,         -- peso de la SBC
    t.ocf_ttm - t.capex_ttm
        - t.buybacks_ttm - t.dividends_ttm                 AS fcf_after_shareholders_ttm, -- A5
    t.net_cash,                                                                        -- A6
    t.capex_ttm   / NULLIF(p.capex_ttm, 0)   - 1           AS capex_yoy,               -- crecimiento interanual
    t.revenue_ttm / NULLIF(p.revenue_ttm, 0) - 1           AS revenue_yoy,
    t.ocf_ttm     / NULLIF(p.ocf_ttm, 0)     - 1           AS ocf_yoy
FROM ttm AS t
LEFT JOIN ttm AS p                                                            -- p = mismo dato un año antes
  ON p.ticker = t.ticker
 AND p.q_idx  = t.q_idx - 4                                                   -- 4 trimestres atrás exactos
 AND p.n_q_capex = 4 AND p.n_q_revenue = 4 AND p.n_q_ocf = 4                  -- solo si ese año estaba completo
WHERE t.n_q_revenue = 4                                                       -- solo filas con 12 meses completos
  AND t.n_q_ocf = 4
  AND t.n_q_capex = 4
ORDER BY t.ticker, t.cal_q;

-- =====================================================================================
-- 12_market_and_scorecard.sql  ·  H6 (mercado) y síntesis: ranking de exposición
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   PARTE A (H6, anexo descriptivo): ¿reacciona peor la bolsa en los trimestres en que el
--   capex crece más que los ingresos? Se mide la rentabilidad de la acción frente al QQQ
--   (Nasdaq-100) entre el cierre anterior al informe y el cierre del día siguiente.
--   Supuesto: la fecha del 10-Q/10-K se usa como fecha de resultados. Las empresas publican
--   los resultados el mismo día o la víspera; la ventana [cierre anterior, día siguiente]
--   cubre ambos casos. Sin expectativas del consenso no se puede hablar de "sorpresa":
--   es una DESCRIPCIÓN, no una causa.
--
--   PARTE B (síntesis): ranking de exposición con las 3 alertas candidatas:
--     1. cash_coverage (A3)              capex / flujo operativo      -> más alto = más expuesto
--     2. wall_pct_operating_income (B6)  muro de amortización (stop_today) -> más alto = más expuesto
--     3. incr_rev_per_capex_lag8 (D2)    retorno incremental          -> más bajo = más expuesto
--   Suma de rangos (sin pesos inventados). Robustez: se repite en 8 casos = 2 escenarios
--   (stop_today, flat_run_rate) x 4 supuestos de vida (implícita, ±1 año, común 1+6 años).
--   Apple, el control, debería salir la menos expuesta: si no, el marco falla.
--
-- ENTRADA : q01_filings, raw_prices, mart_cash, mart_dep_wall, mart_returns
-- SALIDA  : mart_market_events, mart_market_summary, mart_scorecard, mart_scorecard_robustness
-- TÉCNICAS: ASOF JOIN (el precio más cercano en el tiempo), RANK() OVER, agregación condicional
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- PARTE A · BLOQUE 1 · mart_market_events: reacción de la acción en cada informe
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_market_events AS
WITH
events AS (                                                        -- un evento por informe trimestral o anual
    SELECT
        ticker,
        form,
        period_end,
        filed_date,
        filed_date + 1                                     AS next_day,   -- para buscar el cierre posterior
        year(period_end - INTERVAL 45 DAY) * 4
          + quarter(period_end - INTERVAL 45 DAY) - 1      AS q_idx   -- trimestre natural del periodo
    FROM q01_filings
    WHERE form IN ('10-K', '10-Q')
      AND filed_date >= DATE '2018-01-10'                            -- hay precios desde 2018-01-02
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker, period_end
                               ORDER BY filed_date) = 1             -- el primero publicado
),
px AS (                                                            -- precios ajustados
    SELECT ticker, CAST("date" AS DATE) AS d, adj_close
    FROM raw_prices
),
with_pre AS (                                                      -- último cierre ANTES del día del informe
    SELECT e.*, p.d AS pre_date, p.adj_close AS pre_px
    FROM events AS e
    ASOF JOIN px AS p
      ON p.ticker = e.ticker
     AND e.filed_date > p.d                                        -- ASOF: la fecha más cercana que cumpla esto
),
with_post AS (                                                     -- primer cierre a partir del día siguiente
    SELECT w.*, p.d AS post_date, p.adj_close AS post_px
    FROM with_pre AS w
    ASOF JOIN px AS p
      ON p.ticker = w.ticker
     AND w.next_day <= p.d                                         -- el primero en o después del día siguiente
)
SELECT
    w.ticker,
    w.form,
    w.period_end,
    w.filed_date,
    w.q_idx,
    w.pre_date,
    w.post_date,
    w.post_px / w.pre_px - 1                                       AS stock_return,
    qp.adj_close / qa.adj_close - 1                                AS qqq_return,
    (w.post_px / w.pre_px - 1) - (qp.adj_close / qa.adj_close - 1) AS abnormal_return,   -- F1
    c.capex_yoy,
    c.revenue_yoy,
    c.capex_yoy - c.revenue_yoy                                    AS capex_minus_revenue_growth,
    (c.capex_yoy - c.revenue_yoy) > 0                              AS capex_runs_ahead           -- marca del trimestre
FROM with_post AS w
JOIN px AS qa ON qa.ticker = 'QQQ' AND qa.d = w.pre_date           -- QQQ en las mismas fechas
JOIN px AS qp ON qp.ticker = 'QQQ' AND qp.d = w.post_date
LEFT JOIN mart_cash AS c ON c.ticker = w.ticker AND c.q_idx = w.q_idx
ORDER BY w.ticker, w.filed_date;


-- -------------------------------------------------------------------------------------
-- PARTE A · BLOQUE 2 · mart_market_summary: media por empresa y tipo de trimestre
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_market_summary AS
SELECT
    ticker,
    COUNT(*)                                                          AS n_events,
    AVG(abnormal_return) FILTER (WHERE capex_runs_ahead)              AS avg_abn_when_capex_ahead,
    COUNT(*)             FILTER (WHERE capex_runs_ahead)              AS n_capex_ahead,
    AVG(abnormal_return) FILTER (WHERE NOT capex_runs_ahead)          AS avg_abn_otherwise,
    COUNT(*)             FILTER (WHERE NOT capex_runs_ahead)          AS n_otherwise,
    CORR(abnormal_return, capex_minus_revenue_growth)                 AS corr_abn_vs_gap
FROM mart_market_events
GROUP BY ticker
ORDER BY ticker;


-- -------------------------------------------------------------------------------------
-- PARTE B · BLOQUE 3 · mart_scorecard_robustness: ranking con tres vidas útiles
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_scorecard_robustness AS
WITH
peers AS (SELECT * FROM (VALUES ('AMZN'), ('GOOGL'), ('META'), ('MSFT'), ('AAPL')) AS v(ticker)),
common_q AS (                                                      -- último trimestre que tienen las 5
    SELECT MAX(q_idx) AS q_idx
    FROM (SELECT q_idx FROM mart_cash WHERE ticker IN (SELECT ticker FROM peers)
          GROUP BY q_idx HAVING COUNT(DISTINCT ticker) = 5)
),
metrics AS (
    SELECT
        p.ticker,
        w.scenario,
        w.life_case,
        c.cal_q,
        c.cash_coverage,                                            -- alerta 1
        w.wall_pct_operating_income,                                -- alerta 2
        r.incr_rev_per_capex_lag8                                   -- alerta 3
    FROM peers AS p
    JOIN mart_cash    AS c ON c.ticker = p.ticker AND c.q_idx = (SELECT q_idx FROM common_q)
    JOIN mart_returns AS r ON r.ticker = p.ticker AND r.q_idx = c.q_idx
    JOIN mart_dep_wall AS w ON w.ticker = p.ticker
                           AND w.life_case IN ('implied_minus_1y', 'implied', 'implied_plus_1y',
                                               'common_lag1y_6y')   -- 4 supuestos x 2 escenarios = 8 casos
),
ranked AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY cash_coverage DESC)            AS rank_cash,     -- 1 = más expuesto
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY wall_pct_operating_income DESC) AS rank_wall,
        RANK() OVER (PARTITION BY scenario, life_case ORDER BY incr_rev_per_capex_lag8 ASC)    AS rank_return
    FROM metrics
)
SELECT
    *,
    rank_cash + rank_wall + rank_return                                              AS exposure_score, -- menor = más expuesto
    RANK() OVER (PARTITION BY scenario, life_case
                 ORDER BY rank_cash + rank_wall + rank_return)                        AS exposure_rank
FROM ranked
ORDER BY scenario, life_case, exposure_rank;


-- -------------------------------------------------------------------------------------
-- PARTE B · BLOQUE 4 · mart_scorecard: el ranking principal y si cambia con la vida útil
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_scorecard AS
SELECT
    s.ticker,
    s.cal_q,
    s.cash_coverage,
    s.wall_pct_operating_income,
    s.incr_rev_per_capex_lag8,
    s.rank_cash,
    s.rank_wall,
    s.rank_return,
    s.exposure_score,
    s.exposure_rank,
    MIN(r.exposure_rank)                                          AS best_rank_any_case,   -- mejor puesto en los 8 casos
    MAX(r.exposure_rank)                                          AS worst_rank_any_case,  -- peor puesto en los 8 casos
    COUNT(*) FILTER (WHERE r.exposure_rank = 1)                   AS n_cases_most_exposed, -- en cuántos sale 1.ª
    MIN(r.exposure_rank) = MAX(r.exposure_rank)                   AS rank_is_robust        -- mismo puesto en los 8
FROM mart_scorecard_robustness AS s
JOIN mart_scorecard_robustness AS r ON r.ticker = s.ticker
WHERE s.life_case = 'common_lag1y_6y'                             -- caso principal: mismo supuesto para todas
  AND s.scenario  = 'stop_today'                                  -- y solo lo ya comprometido
-- Por qué el supuesto común y no la vida implícita de cada empresa: en la primera pasada Alphabet
-- salía 1.ª solo con su propia calibración, que es la peor del modelo (24 % de error) y tiene el
-- retraso en el límite de la rejilla. Para COMPARAR empresas, un supuesto igual para todas es más
-- defendible; las calibraciones individuales quedan como sensibilidad (los otros 7 casos).
GROUP BY ALL
ORDER BY s.exposure_rank;

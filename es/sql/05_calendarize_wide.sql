-- =====================================================================================
-- 05_calendarize_wide.sql  ·  Trimestre natural y tabla ancha
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Cada empresa tiene su año fiscal: Microsoft cierra en junio, Apple en septiembre y
--   NVIDIA a finales de enero. Para comparar hay que llevar todo a TRIMESTRES NATURALES
--   (ene-mar, abr-jun...). Después se pasa de formato largo (una fila por concepto) a
--   formato ancho (una columna por concepto), que es como se analiza.
--
-- REGLA DE CALENDARIZACIÓN
--   trimestre natural = trimestre de (fecha de cierre - 45 días)
--   Ejemplos: NVIDIA cierra el 30-abr -> 16-mar -> T1. Apple 31-dic -> 16-nov -> T4.
--   Un trimestre fiscal de NVIDIA (feb-abr) tiene 2 de sus 3 meses en T1: se asigna a T1.
--   (Las fechas de la SEC ya vienen redondeadas a fin de mes.)
--
-- ENTRADA : core_fact_fq
-- SALIDA  : core_fact_q_long -> una fila por empresa, concepto y trimestre natural
--           core_fact_q      -> una fila por empresa y trimestre natural, una columna por concepto
-- TÉCNICAS: aritmética de fechas, date_trunc, agregación condicional (equivalente a PIVOT),
--           índice entero de trimestre para usar ventanas con RANGE
-- =====================================================================================

CREATE OR REPLACE TABLE core_fact_q_long AS
SELECT
    ticker,
    concept,
    kind,
    ddate                                                         AS period_end,  -- cierre fiscal real
    date_trunc('quarter', ddate - INTERVAL 45 DAY)::DATE          AS cal_q,       -- primer día del trimestre natural
    year(ddate - INTERVAL 45 DAY) * 4
      + quarter(ddate - INTERVAL 45 DAY) - 1                      AS q_idx,       -- índice entero: 2025T1 = 8100
    value,
    method
FROM core_fact_fq;


CREATE OR REPLACE TABLE core_fact_q AS
SELECT
    ticker,
    cal_q,                                                        -- trimestre natural
    q_idx,                                                        -- índice entero (consecutivo entre trimestres)
    MAX(period_end)                                               AS period_end,   -- cierre fiscal de ese trimestre
    -- agregación condicional: cada columna toma el valor de un concepto (equivale a PIVOT)
    MAX(value) FILTER (WHERE concept = 'revenue')                 AS revenue,
    MAX(value) FILTER (WHERE concept = 'operating_income')        AS operating_income,
    MAX(value) FILTER (WHERE concept = 'net_income')              AS net_income,
    MAX(value) FILTER (WHERE concept = 'operating_cash_flow')     AS operating_cash_flow,
    MAX(value) FILTER (WHERE concept = 'capex')                   AS capex,
    MAX(value) FILTER (WHERE concept = 'depreciation_amortization') AS depreciation_amortization,
    MAX(value) FILTER (WHERE concept = 'stock_based_comp')        AS stock_based_comp,   -- gasto en acciones (no caja)
    MAX(value) FILTER (WHERE concept = 'buybacks')                AS buybacks,
    MAX(value) FILTER (WHERE concept = 'dividends')               AS dividends,
    MAX(value) FILTER (WHERE concept = 'debt_issued')             AS debt_issued,
    MAX(value) FILTER (WHERE concept = 'debt_repaid')             AS debt_repaid,
    MAX(value) FILTER (WHERE concept = 'finance_lease_principal') AS finance_lease_principal,
    MAX(value) FILTER (WHERE concept = 'ppe_net')                 AS ppe_net,
    MAX(value) FILTER (WHERE concept = 'cash')                    AS cash,
    MAX(value) FILTER (WHERE concept = 'short_term_investments')  AS short_term_investments,
    MAX(value) FILTER (WHERE concept = 'debt_noncurrent')         AS debt_noncurrent,
    MAX(value) FILTER (WHERE concept = 'debt_current')            AS debt_current,
    MAX(value) FILTER (WHERE concept = 'commercial_paper')        AS commercial_paper,
    MAX(value) FILTER (WHERE concept = 'accounts_receivable')     AS accounts_receivable,
    MAX(value) FILTER (WHERE concept = 'inventory')               AS inventory
FROM core_fact_q_long
GROUP BY ticker, cal_q, q_idx                                     -- una fila por empresa y trimestre
ORDER BY ticker, cal_q;

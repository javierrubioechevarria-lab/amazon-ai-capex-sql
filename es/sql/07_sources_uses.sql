-- =====================================================================================
-- 07_sources_uses.sql  ·  H3: ¿de dónde sale el dinero y a dónde va?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Hipótesis H3: para pagar la inversión, las empresas recortan la remuneración al
--   accionista o se endeudan más. Se construye, por año natural, un "fuentes y usos":
--     FUENTES: flujo de caja operativo, emisión de deuda a largo plazo
--     USOS   : capex, recompras, dividendos, devolución de deuda, principal de
--              arrendamientos financieros
--   y el peso de cada uso sobre el total. El "funding gap" es lo que los usos superan al
--   flujo operativo: lo que hay que cubrir con deuda o con la caja acumulada.
--
-- LIMITACIONES (ver Q02): solo deuda a largo plazo (Amazon tiene además deuda a corto);
--   Alphabet incluye los arrendamientos en "repayments of debt"; Microsoft no los separa.
--
-- ENTRADA : core_fact_q
-- SALIDA  : mart_sources_uses      -> formato largo: empresa, año, partida, lado, importe, peso
--           mart_funding_gap       -> una fila por empresa y año: usos - flujo operativo
-- TÉCNICAS: GROUP BY + HAVING para años completos, UNPIVOT (de columnas a filas),
--           porcentaje sobre total con SUM() OVER (PARTITION BY)
-- =====================================================================================

CREATE OR REPLACE TABLE mart_sources_uses AS
WITH yearly AS (                                                  -- una fila por empresa y año natural
    SELECT
        ticker,
        year(cal_q)                                     AS yr,
        SUM(operating_cash_flow)                        AS operating_cash_flow,
        SUM(COALESCE(debt_issued, 0))                   AS debt_issued,
        SUM(capex)                                      AS capex,
        SUM(COALESCE(buybacks, 0))                      AS buybacks,
        SUM(COALESCE(dividends, 0))                     AS dividends,
        SUM(COALESCE(debt_repaid, 0))                   AS debt_repaid,
        SUM(COALESCE(finance_lease_principal, 0))       AS finance_lease_principal
    FROM core_fact_q
    WHERE cal_q >= DATE '2015-01-01'
    GROUP BY ticker, year(cal_q)
    HAVING COUNT(operating_cash_flow) = 4                         -- solo años con los 4 trimestres
       AND COUNT(capex) = 4
),
long AS (                                                         -- de columnas a filas (UNPIVOT)
    SELECT ticker, yr, item, amount
    FROM yearly
    UNPIVOT (amount FOR item IN (                                 -- 'item' = nombre de la columna, 'amount' = valor
        operating_cash_flow, debt_issued, capex, buybacks,
        dividends, debt_repaid, finance_lease_principal))
)
SELECT
    ticker,
    yr,
    item,
    CASE WHEN item IN ('operating_cash_flow', 'debt_issued')
         THEN 'source' ELSE 'use' END                             AS side,       -- fuente o uso
    amount,
    amount / NULLIF(SUM(amount) OVER (PARTITION BY ticker, yr,
         CASE WHEN item IN ('operating_cash_flow', 'debt_issued')
              THEN 'source' ELSE 'use' END), 0)                  AS share_of_side -- peso dentro de su lado
FROM long
ORDER BY ticker, yr, side, amount DESC;


CREATE OR REPLACE TABLE mart_funding_gap AS
SELECT
    ticker,
    yr,
    SUM(amount) FILTER (WHERE side = 'use')                       AS total_uses,
    SUM(amount) FILTER (WHERE item = 'operating_cash_flow')       AS operating_cash_flow,
    SUM(amount) FILTER (WHERE side = 'use')
      - SUM(amount) FILTER (WHERE item = 'operating_cash_flow')   AS funding_gap,       -- > 0: hace falta dinero de fuera
    SUM(amount) FILTER (WHERE item = 'capex')
      / NULLIF(SUM(amount) FILTER (WHERE side = 'use'), 0)        AS capex_share_of_uses,
    SUM(amount) FILTER (WHERE item IN ('buybacks', 'dividends'))
      / NULLIF(SUM(amount) FILTER (WHERE side = 'use'), 0)        AS shareholder_share_of_uses
FROM mart_sources_uses
GROUP BY ticker, yr
ORDER BY ticker, yr;

-- =====================================================================================
-- 13_amazon_case.sql  ·  El caso del cliente: Amazon (AWS frente al resto y palancas del consejo)
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   El cliente es el consejo de Amazon. Primero se midieron las cuatro empresas; Amazon salió como
--   la más expuesta en los 8 casos de robustez (Q12) y por eso es el caso de estudio (las otras tres son comparación).
--   Aquí se responde a lo que preguntaría su consejo:
--     A. ¿Cuánto de la inversión es AWS (nube e IA) y cuánto logística? (nota de segmentos del 10-K)
--     B. ¿Cuánto beneficio ha movido la política de vida útil? (cifras declaradas por Amazon, no modelo)
--     C. ¿Qué palancas le quedan? Ritmo de inversión: cuánta caja libera y cuánto baja el muro de
--        amortización con 5 ritmos distintos. (Amazon apenas recompra acciones: esa palanca no existe.)
--     D. ¿Está rindiendo la inversión de AWS? Ventas nuevas de AWS por dólar invertido 1 y 2 años antes.
--     E. ¿Cuánto tendrían que crecer las ventas para que el muro no se coma el beneficio?
--     F. ¿Cuánta capacidad entra por arrendamiento financiero y no por compra? (tendencia 2018-2025)
--     G. ¿Cómo se paga? Caja, flujo libre y deuda a 3T 2026 (datos a mano de la nota de resultados).
--     H. ¿Cuánto de la inversión futura ya está firmado? Compromisos de la nota 7 del 10-K 2025.
--
-- CORTE DE DATOS: el pipeline (zip de la SEC) llega al 2T 2026. El 3T 2026 entra a mano en
-- ref_amzn_latest con su enlace, porque cambia la tesis y el zip del 4T no sale hasta enero.
--
-- ALCANCE DE CADA CIFRA (no mezclar)
--   [Amazon total] el muro de amortización y la caja salen del modelo consolidado (Q09-Q10).
--   [AWS]          ventas, beneficio, altas y amortización del segmento salen de la nota del 10-K.
--   [AWS atribuido] la parte del muro "de AWS" es el muro total por el peso de AWS en las altas:
--                  es una ATRIBUCIÓN, no un dato publicado.
--
-- ENTRADA : ref_amzn_segments, ref_useful_life, mart_capex_series, mart_implied_life, mart_cash
-- SALIDA  : mart_aws_segments, mart_amzn_life_changes, mart_amzn_levers,
--           mart_aws_incremental_return, mart_amzn_growth_needed, mart_amzn_finance_leases,
--           mart_amzn_latest_cash, mart_amzn_commitments
-- TÉCNICAS: agregación condicional para pasar de largo a ancho, LAG por año, JOIN por año extraído
--           de una fecha, rejilla de escenarios con VALUES, misma proyección por cohortes que Q10
-- SUPUESTOS DECLARADOS
--   * Datos de segmentos anuales 2018-2025 (10-K); las "altas" incluyen arrendamientos y obra
--     pendiente de pago, por eso no coinciden exactamente con el capex de caja.
--   * En las palancas el flujo de caja operativo se mantiene en su nivel de los últimos 12 meses.
--   * La parte del muro atribuible a AWS se aproxima con el peso de AWS en las altas de 2024-2025.
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- A · mart_aws_segments: AWS frente a la parte de comercio (Norteamérica + Internacional)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_aws_segments AS
WITH wide AS (                                                     -- de formato largo a ancho, por año
    SELECT
        year,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'net_sales')                 AS aws_sales,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'operating_income')          AS aws_opinc,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'ppe_additions')             AS aws_additions,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'depreciation_amortization') AS aws_dep,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'ppe_net')                   AS aws_ppe,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'net_sales')        AS retail_sales,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'operating_income') AS retail_opinc,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'ppe_additions')    AS retail_additions,
        SUM(value_musd) FILTER (WHERE segment IN ('NA', 'INTL') AND metric = 'depreciation_amortization') AS retail_dep,
        SUM(value_musd) FILTER (WHERE metric = 'net_sales')                                     AS total_sales,
        SUM(value_musd) FILTER (WHERE metric = 'operating_income')                              AS total_opinc,
        SUM(value_musd) FILTER (WHERE metric = 'ppe_additions')                                 AS total_additions,  -- incluye Corporate
        SUM(value_musd) FILTER (WHERE metric = 'depreciation_amortization')                     AS total_dep,
        SUM(value_musd) FILTER (WHERE segment = 'AWS' AND metric = 'finance_lease_additions')    AS aws_fl_additions,
        SUM(value_musd) FILTER (WHERE segment = 'RETAIL' AND metric = 'finance_lease_additions') AS retail_fl_additions
    FROM ref_amzn_segments
    GROUP BY year
)
SELECT
    *,
    aws_additions / total_additions                               AS aws_share_additions,  -- cuánto de la inversión es AWS
    aws_sales / total_sales                                       AS aws_share_sales,
    aws_opinc / total_opinc                                       AS aws_share_opinc,      -- cuánto del beneficio es AWS
    aws_opinc / aws_sales                                         AS aws_op_margin,
    aws_dep / aws_sales                                           AS aws_dep_to_sales,     -- cuánto de cada dólar se va en amortizar
    aws_additions / aws_dep                                       AS aws_additions_to_dep, -- > 1: la base de activos crece
    aws_sales / ((aws_ppe + LAG(aws_ppe) OVER w) / 2)             AS aws_asset_turnover,   -- ventas por dólar instalado
    aws_dep   / LAG(aws_dep)   OVER w - 1                         AS aws_dep_growth,
    aws_sales / LAG(aws_sales) OVER w - 1                         AS aws_sales_growth,
    retail_opinc / retail_sales                                   AS retail_op_margin,
    retail_additions / retail_dep                                 AS retail_additions_to_dep
FROM wide
WINDOW w AS (ORDER BY year)                                       -- el año anterior
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- B · mart_amzn_life_changes: lo que Amazon dice que movió cada cambio de vida útil
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_amzn_life_changes AS
SELECT
    CAST(u.effective_date AS DATE)                                AS effective_date,
    u.asset_class,
    u.old_life_years::VARCHAR                                     AS old_life_years,
    u.new_life_years::VARCHAR                                     AS new_life_years,
    -u.stated_depreciation_change_usd / 1e6                       AS profit_effect_musd,   -- + = sube el beneficio
    -u.stated_depreciation_change_usd / 1e6 / a.total_opinc       AS pct_of_total_opinc,   -- sobre el beneficio de ese año
    -u.stated_depreciation_change_usd / 1e6 / a.aws_opinc         AS pct_of_aws_opinc,     -- "afecta sobre todo a AWS"
    u.impact_note,
    u.source_url
FROM ref_useful_life AS u
JOIN mart_aws_segments AS a
  ON a.year = year(CAST(u.effective_date AS DATE))                -- el año en que entra en vigor
WHERE u.ticker = 'AMZN'
ORDER BY effective_date;


-- -------------------------------------------------------------------------------------
-- C · mart_amzn_levers: la palanca del ritmo de inversión (8 trimestres)
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE mart_amzn_levers AS
WITH
lives AS (                                                        -- dos supuestos de vida útil
    SELECT lag_q, life_q, 'implied' AS life_case FROM mart_implied_life WHERE ticker = 'AMZN'
    UNION ALL
    SELECT 4, 24, 'common_lag1y_6y'                               -- el supuesto común de Q10
),
pace AS (                                                         -- ritmos de inversión frente al actual
    SELECT * FROM (VALUES (0.00, 'stop'), (0.50, 'cut_50pct'), (0.75, 'cut_25pct'),
                          (1.00, 'flat'), (1.25, 'up_25pct'), (1.50, 'up_50pct'))
                 AS v(multiplier, pace_case)                      -- +25 %: ~ el capex real de los 12 meses a 3T 2026
                                                                  -- +50 %: "bastante más" en 2027 (sin cifra: extremo del rango)
),
last AS (SELECT MAX(q_idx) AS last_idx FROM mart_capex_series WHERE ticker = 'AMZN'),
run_rate AS (                                                     -- capex medio de los últimos 4 trimestres
    SELECT AVG(s.capex) AS capex_q
    FROM mart_capex_series AS s, last AS l
    WHERE s.ticker = 'AMZN' AND s.q_idx > l.last_idx - 4
),
series AS (                                                       -- histórico + 8 trimestres futuros por ritmo
    SELECT p.pace_case, s.q_idx, s.capex
    FROM mart_capex_series AS s CROSS JOIN pace AS p
    WHERE s.ticker = 'AMZN'
    UNION ALL
    SELECT p.pace_case, l.last_idx + h.h, p.multiplier * r.capex_q
    FROM pace AS p CROSS JOIN last AS l CROSS JOIN run_rate AS r
    CROSS JOIN range(1, 9) AS h(h)
),
proj AS (                                                         -- amortización modelo de -3 a +8
    SELECT p.pace_case, v.life_case, h.h AS horizon,
           SUM(s.capex) / v.life_q AS dep_model
    FROM pace AS p
    CROSS JOIN lives AS v
    CROSS JOIN last AS l
    CROSS JOIN range(-3, 9) AS h(h)
    JOIN series AS s
      ON s.pace_case = p.pace_case
     AND s.q_idx BETWEEN l.last_idx + h.h - v.lag_q - v.life_q AND l.last_idx + h.h - v.lag_q - 1
    GROUP BY p.pace_case, v.life_case, v.life_q, h.h
    HAVING COUNT(s.capex) = v.life_q
),
agg AS (
    SELECT pace_case, life_case,
           SUM(dep_model) FILTER (WHERE horizon BETWEEN -3 AND 0) AS dep_last4,
           SUM(dep_model) FILTER (WHERE horizon BETWEEN  5 AND 8) AS dep_year2
    FROM proj
    GROUP BY pace_case, life_case
),
latest AS (                                                       -- foto de los últimos 12 meses
    SELECT ocf_ttm, operating_income_ttm, capex_ttm
    FROM mart_cash WHERE ticker = 'AMZN'
    QUALIFY ROW_NUMBER() OVER (ORDER BY q_idx DESC) = 1
),
aws AS (                                                          -- peso de AWS en las altas 2024-2025
    SELECT SUM(aws_additions) / SUM(total_additions) AS aws_share,
           MAX(aws_opinc) FILTER (WHERE year = 2025) * 1e6 AS aws_opinc_2025
    FROM mart_aws_segments WHERE year IN (2024, 2025)
)
SELECT
    a.pace_case,
    p.multiplier,
    a.life_case,
    'Amazon total (model); AWS attributed by share of additions' AS scope,
    4 * p.multiplier * r.capex_q                                   AS capex_next_year,
    lt.ocf_ttm - 4 * p.multiplier * r.capex_q                      AS fcf_next_year,          -- flujo operativo constante
    4 * (1 - p.multiplier) * r.capex_q                             AS cash_freed_vs_flat,     -- caja liberada al año
    a.dep_year2 - a.dep_last4                                      AS dep_increase_year2,
    (a.dep_year2 - a.dep_last4) / lt.operating_income_ttm          AS wall_pct_operating_income,
    (a.dep_year2 - a.dep_last4) * w.aws_share                      AS dep_increase_attrib_aws,
    (a.dep_year2 - a.dep_last4) * w.aws_share / w.aws_opinc_2025   AS wall_pct_aws_opinc_2025
FROM agg AS a
JOIN pace AS p USING (pace_case)
CROSS JOIN run_rate AS r
CROSS JOIN latest AS lt
CROSS JOIN aws AS w
ORDER BY a.life_case, p.multiplier;


-- -------------------------------------------------------------------------------------
-- D · mart_aws_incremental_return: ¿cuántas ventas nuevas trae cada dólar invertido en AWS?
-- -------------------------------------------------------------------------------------
-- [AWS] Ventas nuevas del año (ventas t - ventas t-1) divididas entre las altas de activos de AWS
-- de 1 y de 2 años antes. Un centro de datos tarda en llenarse: por eso se miran los dos desfases.
-- Lectura: 0,5 = cada dólar invertido trajo 50 céntimos de ventas NUEVAS al año (no beneficio).
-- Si baja año tras año mientras la inversión sube, la inversión rinde menos (o aún no ha madurado).
CREATE OR REPLACE TABLE mart_aws_incremental_return AS
SELECT
    year,
    'AWS'                                                         AS scope,
    aws_sales,
    aws_sales - LAG(aws_sales, 1) OVER w_aws                          AS aws_new_sales,         -- ventas nuevas del año
    LAG(aws_additions, 1) OVER w_aws                                  AS aws_additions_lag1,    -- invertido hace 1 año
    LAG(aws_additions, 2) OVER w_aws                                  AS aws_additions_lag2,    -- invertido hace 2 años
    (aws_sales - LAG(aws_sales, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 1) OVER w_aws, 0)                 AS new_sales_per_capex_lag1,
    (aws_sales - LAG(aws_sales, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 2) OVER w_aws, 0)                 AS new_sales_per_capex_lag2,
    (aws_opinc - LAG(aws_opinc, 1) OVER w_aws)
        / NULLIF(LAG(aws_additions, 1) OVER w_aws, 0)                 AS new_opinc_per_capex_lag1  -- beneficio nuevo
FROM mart_aws_segments
WINDOW w_aws AS (ORDER BY year)   -- otro nombre: DuckDB no deja repetir "w" en el mismo archivo
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- E · mart_amzn_growth_needed: crecimiento de ventas necesario para absorber el muro
-- -------------------------------------------------------------------------------------
-- El muro de Q10/Q13-C es BRUTO: cuánto sube la amortización si todo lo demás se queda igual.
-- Pero las ventas también crecen. Pregunta: ¿cuántas ventas nuevas hacen falta para que el
-- beneficio operativo no baje?
--   ventas nuevas necesarias = subida de amortización / margen EBITDA
--   margen EBITDA            = (beneficio operativo + amortización del segmento) / ventas   (año 2025)
-- SUPUESTO FUERTE: cada venta nueva deja el mismo margen EBITDA que la media (los costes que no son
-- amortización crecen en proporción a las ventas). Si el margen de las ventas nuevas es menor, hace
-- falta MÁS crecimiento. Horizonte: el muro compara el año 2 con los últimos 12 meses -> 2 años.
-- Tres ritmos de inversión: igual, +25 % (~ el capex real a 3T 2026) y +50 % (extremo: "bastante
-- más" en 2027, sin cifra). Se compara con el crecimiento real de 2025 y, para AWS, con el de los
-- 12 meses a 3T 2026 (dato a mano de ref_amzn_latest).
CREATE OR REPLACE TABLE mart_amzn_growth_needed AS
WITH base AS (                                                    -- foto de 2025, en millones de USD
    SELECT
        total_sales, total_opinc, total_dep,
        aws_sales, aws_opinc, aws_dep,
        (total_opinc + total_dep) / total_sales                   AS total_ebitda_margin,
        (aws_opinc + aws_dep) / aws_sales                         AS aws_ebitda_margin,
        total_sales / LAG(total_sales) OVER (ORDER BY year) - 1   AS total_growth_actual,
        aws_sales_growth                                          AS aws_growth_actual,
        year
    FROM mart_aws_segments
    QUALIFY year = 2025
),
ttm AS (                                                          -- crecimiento a 12 meses a 3T 2026, AWS y total
    SELECT MAX(value_musd) FILTER (WHERE scope = 'AWS'   AND period_end = DATE '2026-09-30')
         / MAX(value_musd) FILTER (WHERE scope = 'AWS'   AND period_end = DATE '2025-09-30') - 1 AS aws_growth_ttm_q3_2026,
           MAX(value_musd) FILTER (WHERE scope = 'TOTAL' AND period_end = DATE '2026-09-30')
         / MAX(value_musd) FILTER (WHERE scope = 'TOTAL' AND period_end = DATE '2025-09-30') - 1 AS total_growth_ttm_q3_2026
    FROM ref_amzn_latest
    WHERE metric = 'net_sales' AND period_type = 'ttm'
),
wall AS (                                                         -- muro por ritmo y vida (Q13-C), en millones
    SELECT pace_case, life_case,
           dep_increase_year2 / 1e6                               AS dep_increase_total,
           dep_increase_attrib_aws / 1e6                          AS dep_increase_aws
    FROM mart_amzn_levers
    WHERE pace_case IN ('flat', 'up_25pct', 'up_50pct')
),
scoped AS (                                                       -- una fila por alcance: total y AWS
    SELECT w.pace_case, w.life_case, 'Amazon total' AS scope,
           w.dep_increase_total AS dep_increase, b.total_ebitda_margin AS ebitda_margin,
           b.total_sales AS sales_2025, b.total_growth_actual AS growth_actual_2025,
           t.total_growth_ttm_q3_2026 AS growth_actual_ttm_q3_2026
    FROM wall AS w CROSS JOIN base AS b CROSS JOIN ttm AS t
    UNION ALL
    SELECT w.pace_case, w.life_case, 'AWS attributed',
           w.dep_increase_aws, b.aws_ebitda_margin,
           b.aws_sales, b.aws_growth_actual, t.aws_growth_ttm_q3_2026
    FROM wall AS w CROSS JOIN base AS b CROSS JOIN ttm AS t
)
SELECT
    pace_case,
    life_case,
    scope,
    dep_increase                                                  AS dep_increase_musd,
    ebitda_margin,
    dep_increase / ebitda_margin                                  AS new_sales_needed_musd,
    dep_increase / ebitda_margin / sales_2025                     AS growth_needed_2y,      -- acumulado en 2 años
    POWER(1 + dep_increase / ebitda_margin / sales_2025, 0.5) - 1 AS growth_needed_per_year, -- anualizado
    growth_actual_2025,
    growth_actual_ttm_q3_2026,
    COALESCE(growth_actual_ttm_q3_2026, growth_actual_2025)
      - (POWER(1 + dep_increase / ebitda_margin / sales_2025, 0.5) - 1) AS headroom_latest   -- holgura con el dato más reciente
FROM scoped
ORDER BY scope, pace_case, life_case;


-- -------------------------------------------------------------------------------------
-- F · mart_amzn_finance_leases: capacidad que entra por arrendamiento financiero
-- -------------------------------------------------------------------------------------
-- [AWS] y [comercio] Las altas de activos del 10-K INCLUYEN lo que entra por arrendamiento
-- financiero (nota al pie de la tabla de segmentos). Esta tabla muestra qué parte es arrendamiento.
-- Por qué importa: el capex de caja NO incluye esa capacidad (no sale dinero el día uno; se paga
-- después como principal, en financiación). Si la parte arrendada cae, el capex de caja recoge casi
-- toda la inversión y la comparación entre años queda más limpia; si sube, el capex de caja la
-- infraestima. Por eso el "capex ajustado" de Q06 (con principal) es solo un proxy.
CREATE OR REPLACE TABLE mart_amzn_finance_leases AS
SELECT
    year,
    aws_additions,
    aws_fl_additions,
    aws_fl_additions / NULLIF(aws_additions, 0)                   AS aws_fl_share_additions,
    retail_additions,
    retail_fl_additions,
    retail_fl_additions / NULLIF(retail_additions, 0)             AS retail_fl_share_additions
FROM mart_aws_segments
ORDER BY year;


-- -------------------------------------------------------------------------------------
-- G · mart_amzn_latest_cash: cómo se paga la inversión (12 meses a 3T 2026)
-- -------------------------------------------------------------------------------------
-- [Amazon total] Datos a mano de la nota de resultados del 3T 2026 (ref_amzn_latest).
-- Dos definiciones de capex, siempre etiquetadas:
--   bruto = compras de inmovilizado (la que usa el pipeline en Q06)
--   neto  = compras menos ventas de inmovilizado e incentivos (la que usa Amazon en su flujo libre)
-- Financiación: emisión neta de deuda de 12 meses y variación de caja + inversiones financieras.
CREATE OR REPLACE TABLE mart_amzn_latest_cash AS
WITH v AS (                                                       -- una columna por cifra
    SELECT
        MAX(value_musd) FILTER (WHERE metric = 'operating_cash_flow' AND period_end = DATE '2026-09-30') AS ocf_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'capex_gross'   AND period_type = 'ttm' AND period_end = DATE '2026-09-30') AS capex_gross_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'capex_proceeds_incentives' AND period_end = DATE '2026-09-30') AS proceeds_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'free_cash_flow_amazon_def' AND period_end = DATE '2026-09-30') AS fcf_amazon_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'free_cash_flow_amazon_def' AND period_end = DATE '2025-09-30') AS fcf_amazon_ttm_prev,
        SUM(value_musd) FILTER (WHERE metric IN ('proceeds_long_term_debt', 'repayments_long_term_debt',
                                                 'proceeds_short_term_debt', 'repayments_short_term_debt')) AS net_debt_issued_ttm,
        MAX(value_musd) FILTER (WHERE metric = 'long_term_debt' AND period_end = DATE '2025-12-31') AS ltd_dec_2025,
        MAX(value_musd) FILTER (WHERE metric = 'long_term_debt' AND period_end = DATE '2026-09-30') AS ltd_sep_2026,
        MAX(value_musd) FILTER (WHERE metric = 'cash_and_marketable_securities' AND period_end = DATE '2025-12-31') AS cash_dec_2025,
        MAX(value_musd) FILTER (WHERE metric = 'cash_and_marketable_securities' AND period_end = DATE '2026-09-30') AS cash_sep_2026
    FROM ref_amzn_latest
    WHERE scope = 'TOTAL'
),
q2 AS (                                                           -- el mismo dato del pipeline a 2T 2026
    SELECT cash_coverage AS cash_coverage_q2_2026_pipeline, fcf_ttm / 1e6 AS fcf_gross_q2_2026_pipeline
    FROM mart_cash WHERE ticker = 'AMZN'
    QUALIFY ROW_NUMBER() OVER (ORDER BY q_idx DESC) = 1
)
SELECT
    'Amazon total, 12 months to Q3 2026 (hand-entered)'                   AS scope,
    v.ocf_ttm,
    v.capex_gross_ttm,
    v.capex_gross_ttm - v.proceeds_ttm                            AS capex_net_ttm,
    v.capex_gross_ttm / v.ocf_ttm                                 AS cash_coverage_gross,     -- como el pipeline
    (v.capex_gross_ttm - v.proceeds_ttm) / v.ocf_ttm              AS cash_coverage_net,       -- como Amazon
    q2.cash_coverage_q2_2026_pipeline,
    v.ocf_ttm - v.capex_gross_ttm                                 AS fcf_gross_def,
    v.fcf_amazon_ttm                                              AS fcf_amazon_def,
    v.fcf_amazon_ttm_prev,
    q2.fcf_gross_q2_2026_pipeline,
    v.net_debt_issued_ttm,
    v.ltd_dec_2025,
    v.ltd_sep_2026,
    v.ltd_sep_2026 - v.ltd_dec_2025                               AS ltd_change_9m,
    v.cash_sep_2026 - v.cash_dec_2025                             AS cash_change_9m
FROM v CROSS JOIN q2;


-- -------------------------------------------------------------------------------------
-- H · mart_amzn_commitments: ¿cuánto del gasto futuro ya está firmado?
-- -------------------------------------------------------------------------------------
-- Un freno no puede deshacer lo firmado. La nota 7 del 10-K 2025 da los compromisos que aún no
-- están en el balance: arrendamientos firmados que no han empezado, obligaciones de compra
-- (incluyen contenidos digitales, energía, equipos y software: NO todo es capacidad de IA) y otros.
-- Se comparan con el capex de un año para ver qué parte del gasto estaría "atada".
-- LÍMITE: foto a 31-12-2025; la obra en curso ya iniciada tampoco se para sin coste, aunque no sea
-- un contrato. Es una cota baja de lo comprometido, no la cifra exacta.
CREATE OR REPLACE TABLE mart_amzn_commitments AS
WITH c AS (
    SELECT commitment, y2026, y2027, total
    FROM ref_amzn_commitments
    WHERE commitment <> 'total_commitments_all_rows'
),
capex AS (                                                        -- capex bruto de 12 meses a 3T 2026
    SELECT capex_gross_ttm FROM mart_amzn_latest_cash
)
SELECT
    c.commitment,
    c.y2026,
    c.y2027,
    c.total,
    c.y2027 / x.capex_gross_ttm                                   AS y2027_pct_of_capex_ttm
FROM c CROSS JOIN capex AS x
UNION ALL
SELECT 'TOTAL off-balance', SUM(c.y2026), SUM(c.y2027), SUM(c.total),
       SUM(c.y2027) / MAX(x.capex_gross_ttm)
FROM c CROSS JOIN capex AS x
ORDER BY total;

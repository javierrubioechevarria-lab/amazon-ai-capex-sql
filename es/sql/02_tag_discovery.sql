-- =====================================================================================
-- 02_tag_discovery.sql  ·  ¿Cómo llama cada empresa a cada concepto?
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   En XBRL cada cifra lleva una etiqueta (tag). El mismo concepto (p. ej. capex) se etiqueta
--   distinto según la empresa y según el año: Amazon usa PaymentsToAcquireProductiveAssets,
--   Microsoft PaymentsToAcquirePropertyPlantAndEquipment, NVIDIA ha usado tres distintas...
--   Esta consulta DESCUBRE qué etiquetas usa cada empresa leyendo el texto que ve el lector
--   (plabel) en cada línea de los estados financieros. Con ese resultado se construyó
--   data/ref/ref_tag_map.csv (concepto -> etiqueta, con prioridad).
--
-- ENTRADA : raw_pre (cómo se presenta cada línea), q01_filings (para saber la empresa)
-- SALIDA  : q02_candidates -> etiquetas candidatas por empresa para capex y amortización
--           q02_map_usage  -> para cada etiqueta del mapa: en cuántos informes aparece y cuándo
-- TÉCNICAS: JOIN de varias tablas, ILIKE (búsqueda de texto sin mayúsculas), COUNT(DISTINCT),
--           MIN/MAX de fechas, LEFT JOIN para detectar etiquetas del mapa que nunca aparecen
-- HALLAZGOS:
--   * Amazon cambió de etiqueta y de DEFINICIÓN de capex: hasta 2015 la etiqueta antigua
--     era neta de incentivos; la nueva es bruta. Se prioriza la bruta.
--   * La amortización de Microsoft es "Depreciation, amortization, and other": incluye
--     intangibles (Activision desde oct. 2023) y otros conceptos. Alphabet, en cambio,
--     solo informa la depreciación del inmovilizado. Limitación declarada.
--   * Microsoft y Alphabet no separan los pagos de arrendamientos financieros en el
--     estado de flujos (Alphabet los incluye en "Repayments of debt").
-- =====================================================================================


-- -------------------------------------------------------------------------------------
-- BLOQUE 1 · q02_candidates: búsqueda por texto de las líneas de capex y amortización
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q02_candidates AS
SELECT
    f.ticker,                                              -- empresa
    p.tag,                                                 -- etiqueta XBRL usada en esa línea
    p.version,                                             -- taxonomía: 'us-gaap/2024' o el adsh si es etiqueta propia
    (p.version NOT LIKE 'us-gaap%')         AS is_custom,  -- TRUE si la empresa se inventó la etiqueta
    MIN(p.plabel)                           AS example_label,   -- un ejemplo del texto que ve el lector
    COUNT(DISTINCT p.adsh)                  AS n_filings,       -- en cuántos informes aparece
    MIN(f.period_end)                       AS first_period,    -- primera vez
    MAX(f.period_end)                       AS last_period      -- última vez
FROM raw_pre AS p                                          -- una fila por línea presentada en un estado
JOIN q01_filings AS f                                      -- para saber de qué empresa es cada informe
  ON f.adsh = p.adsh
WHERE f.form IN ('10-K', '10-Q')                           -- solo cuentas de la empresa (sin 8-K ni 11-K)
  AND p.stmt = 'CF'                                        -- solo el estado de flujos de efectivo
  AND (   p.plabel ILIKE '%property and equipment%'        -- ILIKE = LIKE sin distinguir mayúsculas
       OR p.plabel ILIKE '%property, plant%'
       OR p.plabel ILIKE '%productive assets%'
       OR p.plabel ILIKE '%depreciation%')
GROUP BY f.ticker, p.tag, p.version                        -- una fila por empresa-etiqueta-taxonomía
ORDER BY f.ticker, n_filings DESC;


-- -------------------------------------------------------------------------------------
-- BLOQUE 2 · q02_map_usage: ¿se usan de verdad las etiquetas del mapa?
-- -------------------------------------------------------------------------------------
CREATE OR REPLACE TABLE q02_map_usage AS
WITH used AS (                                             -- etiquetas presentes en las cuentas de cada empresa
    SELECT
        f.ticker,
        p.tag,
        COUNT(DISTINCT p.adsh)  AS n_filings,              -- informes en que aparece
        MIN(f.period_end)       AS first_period,
        MAX(f.period_end)       AS last_period
    FROM raw_pre AS p
    JOIN q01_filings AS f ON f.adsh = p.adsh
    WHERE f.form IN ('10-K', '10-Q')
    GROUP BY f.ticker, p.tag
)
SELECT
    m.concept,                                             -- concepto económico (capex, revenue...)
    m.ticker,
    m.tag,
    CAST(m.priority AS INTEGER)   AS priority,             -- 1 = etiqueta preferida
    m.statement,                                           -- estado en que debe aparecer (IS, BS, CF)
    COALESCE(u.n_filings, 0)      AS n_filings,            -- 0 = etiqueta del mapa que esta empresa nunca usó
    u.first_period,
    u.last_period,
    m.note                                                 -- explicación de la elección
FROM ref_tag_map AS m
LEFT JOIN used AS u                                        -- LEFT: queremos ver también las que no aparecen
  ON u.ticker = m.ticker
 AND u.tag    = m.tag
ORDER BY m.concept, m.ticker, priority;

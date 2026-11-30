-- =====================================================================================
-- 04_quarterize.sql  ·  De acumulados a trimestres sueltos
-- =====================================================================================
-- QUÉ PIDE ESTE APARTADO
--   Las empresas no siempre publican el trimestre suelto. El estado de flujos de un 10-Q
--   suele venir ACUMULADO desde el inicio del año fiscal (el 2º trimestre trae 6 meses),
--   el cuarto trimestre no tiene 10-Q (solo el anual del 10-K) y Amazon publica además
--   cifras de "últimos 12 meses". Aquí se obtiene una cifra de UN trimestre para cada
--   empresa, concepto y fecha de cierre.
--
-- LA IDEA CLAVE (pregunta de entrevista)
--   Una cifra con qtrs = k que termina en la fecha d cubre los k trimestres que acaban en d.
--   Si a esa cifra le restas la de k-1 trimestres que termina en d - 3 meses, las dos
--   empiezan el mismo día, así que la resta es exactamente el trimestre que acaba en d:
--       trimestre(d) = V(d, k) - V(d - 3 meses, k - 1)
--   Sirve igual para el Q2 (6 meses - 3 meses), el Q4 (12 meses del 10-K - 9 meses del Q3)
--   y para cualquier calendario fiscal (Microsoft, Apple, NVIDIA). Es más general que un
--   LAG "dentro del año fiscal".
--
-- LA SEGUNDA IDEA: reexpresiones implícitas
--   Un 10-Q con el trimestre (qtrs 1) y el acumulado (qtrs k) implica, por resta, el acumulado
--   de k-1 trimestres hasta el cierre anterior, YA REEXPRESADO. Ejemplo real: Microsoft
--   publicó una amortización de 13.061 M$ para jul-sep 2025; tres meses después su acumulado
--   de 6 meses implicaba 8.147 M$ para ese mismo trimestre (reclasificó "other"). Si no se
--   usa la versión implícita, los 4 trimestres del año fiscal 2026 no suman el anual.
--
-- ENTRADA : stg_fact
-- SALIDA  : core_fact_fq     -> ticker, concept, kind ('flow'/'balance'), ddate, value, method
--           core_fact_annual -> cifras de 4 trimestres (año fiscal o 12 meses) para Q09
-- TÉCNICAS: self-join con desplazamiento de fechas, UNION ALL, QUALIFY con prioridad de métodos
-- =====================================================================================

CREATE OR REPLACE TABLE core_fact_fq AS
WITH
flows AS (                                                -- solo conceptos de flujo (resultados y caja)
    SELECT ticker, concept, ddate, qtrs, value, filed_date, adsh, 0 AS is_implied
    FROM stg_fact
    WHERE statement <> 'BS'
),
implied AS (                                              -- acumulados anteriores implícitos y reexpresados
    SELECT
        a.ticker,
        a.concept,
        last_day(a.ddate - INTERVAL 3 MONTH)::DATE  AS ddate,      -- cierre del trimestre anterior
        a.qtrs - 1                                  AS qtrs,       -- un trimestre menos de duración
        a.value - b.value                           AS value,      -- acumulado - trimestre = acumulado anterior
        a.filed_date,                                               -- fecha del informe que lo implica
        a.adsh,
        1                                           AS is_implied
    FROM flows AS a                                         -- a: acumulado de k trimestres
    JOIN flows AS b                                         -- b: trimestre suelto del MISMO informe
      ON b.ticker  = a.ticker
     AND b.concept = a.concept
     AND b.ddate   = a.ddate
     AND b.adsh    = a.adsh                                 -- mismo informe: cifras coherentes entre sí
     AND b.qtrs    = 1
    WHERE a.qtrs BETWEEN 2 AND 4
),
pool AS (                                                 -- todas las cifras disponibles, la más reciente gana
    SELECT *
    FROM (SELECT * FROM flows UNION ALL SELECT * FROM implied)
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY ticker, concept, ddate, qtrs
        ORDER BY filed_date DESC,                           -- la versión más reciente
                 is_implied ASC                             -- a igualdad, la publicada antes que la implícita
    ) = 1
),
direct AS (                                               -- trimestre publicado (o implícito) tal cual
    SELECT ticker, concept, ddate, value,
           CASE WHEN is_implied = 1 THEN 'implied_restated' ELSE 'direct' END AS method,
           1 AS k                                           -- k = 1: método preferido
    FROM pool
    WHERE qtrs = 1
),
derived AS (                                              -- trimestre por diferencia de acumulados
    SELECT
        cur.ticker,
        cur.concept,
        cur.ddate,
        cur.value - prev.value   AS value,                  -- V(d, k) - V(d - 3 meses, k - 1)
        'derived'                AS method,
        cur.qtrs                 AS k                       -- se prefiere la resta con menos trimestres
    FROM pool AS cur
    JOIN pool AS prev
      ON prev.ticker  = cur.ticker
     AND prev.concept = cur.concept
     AND prev.qtrs    = cur.qtrs - 1                        -- un trimestre menos...
     AND prev.ddate   = last_day(cur.ddate - INTERVAL 3 MONTH)::DATE   -- ...que termina 3 meses antes
    WHERE cur.qtrs BETWEEN 2 AND 4
),
quarterly AS (                                            -- una cifra por trimestre: directa si existe
    SELECT *
    FROM (SELECT * FROM direct UNION ALL SELECT * FROM derived)
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker, concept, ddate ORDER BY k) = 1
)
SELECT ticker, concept, 'flow' AS kind, ddate, value, method
FROM quarterly
UNION ALL                                                 -- los saldos de balance no necesitan conversión
SELECT ticker, concept, 'balance' AS kind, ddate, value, 'balance' AS method
FROM stg_fact
WHERE statement = 'BS';


-- Cifras de 4 trimestres (año fiscal; en Amazon también "últimos 12 meses").
-- Se usan en Q09 para estimar el capex trimestral de años sin datos trimestrales (2012-2014).
CREATE OR REPLACE TABLE core_fact_annual AS
SELECT ticker, concept, ddate, value, filed_date
FROM stg_fact
WHERE statement <> 'BS'
  AND qtrs = 4;

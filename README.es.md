# AI Capex: ¿está Amazon invirtiendo demasiado pronto?

*[Read in English](README.md)*

**Respuesta, en dos partes.**
- **En beneficio, no.** Las ventas de AWS crecieron un 32 % en los 12 meses hasta el 3T 2026, más deprisa que la amortización que añadirá su inversión en IA.
- **En caja, sí.** Amazon invierte un 28 % más de lo que genera con su actividad y ya cubre la diferencia con deuda: su deuda a largo plazo subió 107.500 M$ en nueve meses.

Caso estilo consultoría construido en SQL (DuckDB) con los informes de la SEC:
- **Cliente:** el consejo de Amazon.
- **Comparación:** Microsoft, Alphabet y Meta.
- **Referencias:** NVIDIA, como proveedor, y Apple, como control.

> Estado: análisis cerrado; última ejecución el 09-12-2026 con datos del 3T 2026. Cada cifra, con su fuente y estado, está en [`docs/figures_register.md`](docs/figures_register.md); cómo está construido, en [`docs/methodology.es.md`](docs/methodology.es.md); cada tabla y columna, en [`docs/data_dictionary.es.md`](docs/data_dictionary.es.md).

## Hallazgos

| # | Hallazgo | Cifra | Fuente |
|---|---|---|---|
| 1 | Amazon es la más expuesta de las cuatro que más invierten | Primera en los 8 escenarios de robustez; Apple (control), la última | Datos de la SEC, Q12 |
| 2 | El capex supera al flujo de caja operativo | Capex bruto / flujo operativo: 107 % (12 meses a 2T 2026) → 128 % (12 meses a 3T 2026) | SEC, Q06; 3T a mano |
| 3 | El agujero ya se paga con deuda | Flujo libre de −42.400 M$ (definición de Amazon); deuda a largo plazo de 65.600 a 173.100 M$ (dic. 2025 → sept. 2026) | Nota de resultados del 3T 2026 |
| 4 | Las ventas de AWS aceleran | +39,3 % en el 3T 2026; +32,4 % en 12 meses; cartera de 578.000 M$ | Nota de resultados del 3T 2026 |
| 5 | El retorno por dólar aún no mejora | Ventas nuevas de AWS por dólar invertido el año anterior: 1,02 (2021) → 0,40 (2025) → 0,41 (12 meses a 3T 2026) | Nota de segmentos del 10-K, Q13 |
| 6 | La cifra de Burry exige que casi todo el capex sean servidores | Vidas de 4 años en vez de 6 restan a las cuatro un 4-5 % del beneficio operativo de 3 años con un peso de servidores realista, y un 12,6 % solo si todo el capex fueran servidores. La cifra de Burry, según la prensa, es de 176.000 M$ e incluye también a Oracle | Q14 |
| 7 | Poco del gasto de 2027 está atado por contrato | Los compromisos fuera de balance que vencen en 2027 suman 19.600 M$, frente a 215.000 M$ de capex en los últimos 12 meses | 10-K 2025, nota 7 |
| 8 | AWS puede absorber el muro; Amazon en conjunto se queda algo corto | Al ritmo actual (+25 %), la amortización sube en dos años un 49-51 % del beneficio operativo. Para absorberlo AWS necesita crecer un 18-24 % al año y crece un 32 % (8-14 puntos de margen); Amazon en conjunto crece un 15,4 % en los mismos 12 meses y necesita un 15-16 % invirtiendo igual y un 17-18 % al ritmo actual (le faltan 2-3 puntos) | Q13-C, Q13-E |

![Cobertura de caja: capex sobre flujo de caja operativo, 2019-2026](outputs/charts/es/01_cash_coverage.png)

![Crecimiento de ventas necesario para absorber el muro de amortización, AWS frente a Amazon total](outputs/charts/es/06_growth_needed.png)

**Recomendación (propuesta de este análisis):** seguir invirtiendo, con un freno por fases pactado de antemano. Lo activarían cuatro señales:
1. Conversión de la cartera en ventas.
2. Retorno de la capacidad nueva.
3. Financiación con deuda del flujo libre negativo.
4. Concentración de clientes. Amazon no la publica, así que hay que pedirla.

## Datos

- **Financial Statement Data Sets de la SEC** (`sub`, `num`, `tag`, `pre`), del 1T 2009 al 2T 2026, para seis empresas. Se incluye Google Inc (CIK 1288776) para que la historia de Alphabet llegue a antes de 2015.
- **3T 2026 a mano.** El 10-Q presentado en octubre entra en el fichero de la SEC del 4T, que sale en enero, así que las cifras del 3T salen de la nota de resultados de Amazon ([`data/ref/ref_amzn_latest.csv`](data/ref/ref_amzn_latest.csv)), cada una con su enlace. El corte está documentado en [`docs/decision_log.md`](docs/decision_log.md).
- **Tablas de referencia hechas a mano** en `data/ref/`, cada fila con el enlace a su fuente. Recogen:
  - La nota de segmentos de Amazon, 2018-2025.
  - Las altas por arrendamiento financiero.
  - Los cambios de vida útil, verificados en los 10-K.
  - Los compromisos firmados (nota 7).

## Método

```
Zips de la SEC ─► 03 datos limpios ─► 04 trimestres ─► 05 trimestres naturales ─► 06-08 caja, fuentes y usos, amortización
                                                              │
                                                              └► 09 modelo por cohortes ─► 10 muro de amortización ─► 12 ranking
                                                                 11 retornos / NVIDIA ─────────────────────────────┘
13 caso Amazon (AWS frente a comercio, palancas, crecimiento necesario, financiación, compromisos) · 14 prueba de Burry
```

- **Reconstrucción trimestral:**
  - Trimestre = acumulado(t) − acumulado(t−1), con el acumulado reexpresado del mismo informe cuando lo hay.
  - Los años fiscales se pasan a trimestres naturales.
- **Modelo por cohortes:** cada trimestre de capex se amortiza tras un retraso de obra *D* y durante una vida *L*.
  - *D* y *L* se calibran contra la amortización real (error medio desde 2021). Amazon se calibra de forma anual, contra la amortización del inmovilizado de la nota de segmentos.
  - Se informa del rango de combinaciones (*D*, *L*) casi igual de buenas, no solo de la mejor.
- **Robustez:** 4 supuestos de vida × 2 ritmos de inversión = 8 escenarios.
- **SQL:**
  - Cadenas de CTE, funciones ventana con marcos `RANGE`, `QUALIFY`, `LAG`, autouniones, `UNPIVOT`.
  - Agregados con `FILTER`, `ASOF JOIN`, `GROUPING SETS`, `generate_series`.

## Cómo lo he comprobado

- **7 comprobaciones automáticas** (`sql/99_checks/`) pasan en cada ejecución:
  - Sin duplicados.
  - Los trimestres suman el año.
  - Un valor por trimestre natural.
  - Signos.
  - Sin huecos en los conceptos clave.
  - Rango de rentabilidades de precio.
  - Los segmentos de Amazon suman el total de la SEC.
- **Cuadre con los 10-K** ([`docs/reconciliation.md`](docs/reconciliation.md)):
  - Capex, flujo operativo y remuneración en acciones del último ejercicio de las seis empresas: **20 de 20 cifras cuadran al millón**.
  - Además, 48 cifras de la nota de segmentos de Amazon metidas a mano.
- **Apple como control:** no está en la carrera de la inversión en IA y sale la última en todos los escenarios.

## Limitaciones

- **Deterioros:** no se proyectan.
- **Crecimiento necesario:** supone que las ventas nuevas dejan el margen EBITDA medio.
- **Peso de servidores:** el 32-42 % es el de Amazon, aplicado a las cuatro empresas.
- **Parte de AWS en el muro:** es un reparto según su peso en las altas, no un dato publicado.
- **Burry:** su publicación original no se pudo leer; la cifra se cita de la prensa.
- **Cartera:** Amazon no publica su concentración por cliente.

## Cómo reproducirlo (Windows PowerShell)

```
pip install -r requirements.txt
$env:SEC_USER_AGENT = "Tu Nombre tu@email"
py python\download_sec.py --start 2009q1 --end 2026q2
py python\run_all.py
py python\charts.py
py python\charts.py --lang en
```

`run_all.py` ejecuta todas las consultas en orden, pasa las comprobaciones (PASS = 0 filas) y exporta todas las tablas `mart_*` a `outputs/tables/`.

## Repositorio

| Carpeta | Qué contiene |
|---|---|
| `sql/` | 14 consultas, más la preparación y las comprobaciones, comentadas línea a línea (en inglés) |
| `es/sql/`, `es/python/` | El mismo código con los comentarios originales en español |
| `python/` | Solo descarga, ejecución y gráficos; todo el análisis es SQL |
| `data/ref/` | Tablas de referencia hechas a mano, con sus fuentes |
| `docs/` | Registro de decisiones, registro de cifras, cuadre, metodología y diccionario de datos |
| `outputs/charts/` | Gráficos en español e inglés (`*_slides` = sin títulos, para la presentación) |

*Autor: Javier Rubio Echevarria, Matemáticas y Ciencia de Datos (UCM). No es una recomendación de inversión.*

# Metodología

*Versión en inglés: [methodology.md](methodology.md)*

Este documento explica cómo está construido el análisis, paso a paso, y por qué existe cada paso. Cada apartado indica qué archivo SQL hace el trabajo. Las decisiones y las alternativas descartadas están en [decision_log.md](decision_log.md); cada cifra con su fuente, en [figures_register.md](figures_register.md); cada tabla y columna, en [data_dictionary.es.md](data_dictionary.es.md).

## 1. La pregunta y el marco

**Cliente:** el consejo de administración de Amazon. **Pregunta:** ¿está Amazon invirtiendo en capacidad de IA demasiado pronto?

La pregunta se divide en seis hipótesis que se pueden comprobar:

| Hipótesis | Pregunta | Consulta |
|---|---|---|
| H1 Caja | ¿Se paga el capex con la caja que genera el negocio? | Q06 |
| H2 Amortización | ¿Crece la amortización más que las ventas, qué vida útil la explica y cuánta amortización llega en los próximos dos años? | Q08, Q09, Q10 |
| H3 Financiación | ¿De dónde sale el dinero? ¿La inversión le quita sitio a la remuneración del accionista o añade deuda? | Q07 |
| H4 Retorno | ¿Trae la inversión ventas nuevas? | Q11 |
| H5 Espejo | ¿Siguen las ventas de NVIDIA al capex de las cuatro grandes? | Q11 |
| H6 Mercado | ¿Reacciona peor la acción cuando el capex crece más que las ventas? (solo descriptivo) | Q12 |

**Empresas.** Amazon es el cliente. Microsoft, Alphabet y Meta son las comparables: con Amazon, las cuatro que más invierten en IA. NVIDIA es el principal proveedor (H5). Apple es el **control**: una gran tecnológica que no construye centros de datos de IA a la misma escala. Si el marco dijera que Apple está expuesta, el marco estaría mal.

## 2. Datos

**Fuente.** Los Financial Statement Data Sets de la SEC, de 2009T1 a 2026T2: todos los 10-K y 10-Q presentados en XBRL, un zip por trimestre, descargados con `python/download_sec.py`. Se usan cuatro tablas: `sub` (una fila por informe), `num` (todas las cifras), `tag` (definición de las etiquetas) y `pre` (cómo se presenta cada línea).

**Por qué esta fuente.** Es gratuita y oficial, cubre a todas las cotizadas de EE. UU. con el mismo formato y es lo que las propias empresas presentaron. El coste es que viene en bruto: la misma cifra aparece muchas veces, cada empresa etiqueta los conceptos a su manera y muchas cifras son acumuladas del año. Los pasos 3 a 5 resuelven eso.

**Datos metidos a mano** (en `data/ref/`, con el enlace a la fuente en cada fila), solo donde los datos de la SEC no llegan:
- La nota de segmentos de Amazon (AWS, Norteamérica, Internacional), 2018-2025, de los 10-K.
- El 3T 2026 de Amazon, de la nota de resultados, porque el zip de la SEC que lo contiene no sale hasta enero (ver apartado 10).
- Los compromisos de Amazon que aún no están en el balance, de la nota 7 del 10-K de 2025.
- Los cambios de vida útil declarados por cada empresa y su efecto.
- El mapa concepto → etiqueta que sale de Q02.

**Cotizaciones** (solo H6): cierres diarios ajustados, descargados con `python/download_prices.py`.

## 3. De los informes a una sola cifra limpia (Q01-Q03)

**Q01 · Universo.** Qué informes hay de cada empresa y si hay huecos o duplicados. Encontró que Google Inc (CIK 1288776) presentó las cuentas hasta que se creó Alphabet en 2015, y que un 10-Q aparece con los dos nombres; se queda el de Alphabet. Los 8-K y 11-K se excluyen porque no son las cuentas de la empresa.

**Q02 · Descubrir etiquetas.** El mismo concepto se etiqueta distinto según la empresa y el año (NVIDIA usó tres etiquetas para el capex). Esta consulta busca en el texto que ve el lector en cada línea de los estados financieros para encontrar las etiquetas candidatas. El resultado se convirtió en `ref_tag_map.csv`: concepto → etiqueta, con prioridad y motivo.

**Q03 · Cifras limpias.** Una cifra por empresa, concepto, fecha de cierre y duración. Reglas:
- Solo 10-K y 10-Q.
- Solo dólares y cifras consolidadas (sin segmento ni filial).
- Duración coherente con el estado: saldos para el balance, flujos para la cuenta de resultados y el estado de flujos de caja.
- Si quedan varias candidatas: primero la etiqueta preferida, después el informe más reciente (incluye las reexpresiones) y después Alphabet antes que Google Inc.

Coste de quedarse con la última versión: el análisis ve la historia reexpresada de hoy, no lo que sabía el mercado en cada momento.

## 4. De cifras acumuladas a trimestres (Q04)

En los 10-Q, el estado de flujos de caja viene acumulado desde el inicio del año fiscal, y el cuarto trimestre ni siquiera tiene 10-Q. La identidad clave:

> trimestre(d) = V(d, k trimestres) − V(d − 3 meses, k − 1 trimestres)

Las dos cifras empiezan el mismo día, así que la diferencia es exactamente el trimestre que acaba en `d`. Funciona para cualquier trimestre y cualquier calendario fiscal.

Una segunda idea arregla las reexpresiones. Un 10-Q que da a la vez el trimestre y el acumulado implica, restando, el acumulado anterior **ya reexpresado**. Sin esto, los cuatro trimestres del año fiscal 2026 de Microsoft no sumaban su cifra anual.

La comprobación c02 confirma que los cuatro trimestres calculados suman la cifra anual publicada, con un margen del 1 %, desde el año fiscal 2018.

## 5. Trimestres naturales y tabla ancha (Q05)

Los años fiscales no coinciden: Microsoft cierra en junio, Apple en septiembre y NVIDIA a finales de enero. Cada trimestre se asigna a un trimestre natural con:

> trimestre natural = trimestre de (fin del periodo fiscal − 45 días)

Así, cada trimestre fiscal va al trimestre natural que contiene la mayoría de sus meses. Después los datos pasan a una fila por empresa y trimestre, con una columna por concepto, y un índice entero de trimestre (`q_idx`) para que las funciones de ventana midan la distancia en trimestres naturales y no en filas.

## 6. Caja, financiación y tendencias de la amortización (Q06-Q08)

Todas las métricas de flujo usan los **últimos doce meses (TTM)**, la suma de los cuatro últimos trimestres, que elimina la estacionalidad. Solo se calcula un TTM si están los cuatro trimestres.

**Q06 · Cobertura de caja (H1).** La métrica principal es **cobertura de caja = capex / flujo de caja operativo**. Por encima del 100 %, la empresa invierte más caja de la que genera su negocio. Variantes:
- Sumando el principal de los arrendamientos financieros: una aproximación a la salida de caja, solo donde se publica.
- Quitando la compensación en acciones (SBC) del flujo de caja operativo: la cobertura «como si a los empleados se les pagara en efectivo».

También se calculan la intensidad de capex, el flujo de caja libre, el flujo de caja libre después de recompras y dividendos, y la caja neta.

**Definición de capex.** El pipeline usa el **capex bruto** (compras de inmovilizado material). El flujo de caja libre que publica Amazon usa el capex **neto** de ventas de activos e incentivos. En el caso Amazon aparecen los dos, siempre etiquetados.

**Q07 · Fuentes y usos (H3).** Para cada año natural, las fuentes (flujo de caja operativo, deuda emitida) frente a los usos (capex, recompras, dividendos, deuda devuelta, principal de arrendamientos). El **hueco de financiación** es cuánto superan los usos al flujo de caja operativo.

**Q08 · Tendencias de la amortización (H2a).** Amortización / capex (por debajo de 1, la base de activos sigue creciendo y la amortización subirá) y crecimiento de la amortización frente al de las ventas. Los cambios de vida útil se marcan en el trimestre en que entraron en vigor.

## 7. El modelo de amortización por cohortes (Q09)

Es el núcleo del proyecto. La amortización se reconstruye a partir del capex. El capex de cada trimestre es una **cohorte** que se amortiza a partes iguales durante `L` trimestres, empezando tras un retraso de construcción de `D` trimestres (un centro de datos no se amortiza hasta que entra en servicio).

> amortización del modelo(t) = [capex(t−D−L) + … + capex(t−D−1)] / L

**Calibración.** Se prueban todas las combinaciones de `D` (0-12 trimestres) y `L` (3-15 años, de medio en medio año). Se queda la que tiene el menor error porcentual absoluto medio frente a la amortización publicada desde 2021. Esa `L` es la **vida útil implícita**: una mezcla de terrenos, edificios y servidores, no la vida de un servidor. La historia de capex empieza en 2007; donde no hay trimestre, se usa la cifra anual dividida entre cuatro.

**Amazon se calibra de otra forma.** Su línea de amortización del estado de flujos incluye también el contenido de vídeo y música y la amortización de arrendamientos operativos: 65.800 M$ en 2025, frente a 41.900 M$ de amortización del inmovilizado. Calibrar con la cifra grande daba una vida implícita de 4 años, artificialmente corta. Por eso Amazon se calibra por años, 2021-2025, frente a la amortización del inmovilizado de la nota de segmentos. Resultado: 8 años.

**Identificabilidad.** Para cada empresa, la consulta guarda también cuántas combinaciones quedan a menos de 1 punto del mejor error y qué rango de vidas cubren. Un rango estrecho significa que la vida está bien identificada; uno ancho, que los datos no distinguen entre vidas.

| Empresa | Vida implícita | Retraso (trimestres) | Error | Rango casi igual de bueno |
|---|---|---|---|---|
| Amazon | 8,0 años | 0 | 14,1 % | 7,5-9,0 años |
| Microsoft | 6,0 años | 0 | 10,3 % | 5,0-6,0 años |
| Alphabet | 14,0 años | 0 | 14,3 % | 13,0-14,0 años |
| Meta | 9,5 años | 1 | 6,8 % | 6,5-10,5 años |
| NVIDIA | 3,0 años | 0 | 20,7 % | 3,0 años |
| Apple | 6,5 años | 10 | 5,5 % | 6,0-8,0 años |

Los 14 años de Alphabet y el error alto de NVIDIA son el motivo por el que la comparación principal no depende de la calibración de cada empresa (apartado 9).

## 8. El muro de amortización (Q10)

Con el modelo de cohortes, la amortización se proyecta 8 trimestres hacia delante en dos escenarios:
- **stop_today:** no se invierte más. Da la amortización que ya está comprometida.
- **flat_run_rate:** el capex se mantiene en la media de los cuatro últimos trimestres.

Se prueban seis supuestos de vida: la implícita, ±1 año, 4 y 6 años fijos, y un **supuesto común** para todas (1 año de construcción y 6 de vida).

> **muro** = (amortización del año 2 − amortización de los últimos 12 meses) / beneficio operativo de los últimos 12 meses

El muro es bruto: supone que las ventas no crecen. Las comparaciones son siempre modelo contra modelo, así que el sesgo del propio modelo se anula.

**Elección de vida** (B7): amortización de los cuatro últimos trimestres con 4 años de vida menos con 6 años, en porcentaje del beneficio operativo. Mide cuánto beneficio depende de una decisión contable.

## 9. Retorno, NVIDIA y el ranking de exposición (Q11-Q12)

**Q11 · Retorno (H4).** Rotación de activos (ventas / inmovilizado neto medio) y **retorno incremental**: el aumento interanual de las ventas TTM dividido entre el capex TTM de 4, 8 o 12 trimestres antes. Se muestran tres retrasos porque el resultado depende mucho de cuál se elija.

**Q11 · Espejo (H5).** Correlación entre el capex conjunto de las cuatro grandes y las ventas de NVIDIA, con retrasos de −4 a +4 trimestres, en niveles y en tasas de crecimiento. Dos series que suben a la vez correlacionan en niveles de todas formas; la que cuenta es la correlación de las tasas de crecimiento.

**Q12 · Mercado (H6).** La rentabilidad de la acción frente al Nasdaq-100 (QQQ), del cierre anterior al informe al cierre del día siguiente, separando los trimestres en que el capex creció más que las ventas. Sin las expectativas de los analistas, es una descripción, no una causa.

**Q12 · Ranking.** Tres alertas: cobertura de caja (más alta, peor), el muro (más alto, peor) y el retorno incremental a 8 trimestres (más bajo, peor). Las empresas se ordenan en cada alerta y se suman los puestos, sin pesos inventados. El ranking se repite en **8 casos**: 2 escenarios × 4 supuestos de vida. El caso principal usa el supuesto común y el escenario stop_today.

**Resultado:** Amazon es la más expuesta en los 8 casos, y Apple la menos expuesta en los 8, como debe pasar con un control.

## 10. El caso Amazon (Q13)

Cada cifra lleva su ámbito, y los ámbitos nunca se mezclan:
- **[Amazon total]:** cifras consolidadas y el modelo.
- **[AWS]:** cifras de la nota de segmentos del 10-K.
- **[AWS atribuido]:** el muro total multiplicado por el peso de AWS en las altas de activos de 2024-2025. Es una atribución, no una cifra publicada.

| Bloque | Pregunta |
|---|---|
| A | ¿Cuánto de la inversión es AWS y cómo se compara AWS con el comercio? |
| B | ¿Cuánto beneficio movió cada cambio de vida útil, según la propia Amazon? |
| C | **Palancas:** seis ritmos de inversión (parar, −50 %, −25 %, igual, +25 %, +50 %) con dos vidas. Cuánta caja libera cada uno y cómo de grande es el muro |
| D | Retorno incremental de AWS: ventas nuevas de AWS por dólar de altas de AWS de 1 y 2 años antes |
| E | **Crecimiento necesario:** el crecimiento de ventas que evitaría que el muro reduzca el beneficio operativo |
| F | Cuánta capacidad entra por arrendamientos financieros en vez de por compras |
| G | Cómo se paga la inversión, 12 meses a 3T 2026 |
| H | Cuánto del gasto futuro ya está firmado |

**Crecimiento necesario (E):**

> ventas nuevas necesarias = subida de la amortización / margen EBITDA (2025)
> crecimiento necesario al año = (1 + ventas nuevas necesarias / ventas 2025)^(1/2) − 1

El crecimiento necesario se compara con el crecimiento real de los 12 meses a 3T 2026, la misma ventana para los dos ámbitos: AWS +32,4 %, Amazon en conjunto +15,4 % (metidos a mano desde la nota de resultados). AWS tiene de 8 a 14 puntos de margen; Amazon en conjunto va justo si invierte igual y se queda 2-3 puntos corto al ritmo actual.

El supuesto fuerte es que las ventas nuevas dejan el mismo margen EBITDA medio: 52 % en AWS, 17 % en Amazon en conjunto. Si las ventas de IA dejan menos, hace falta más crecimiento.

**Corte de datos.** El pipeline de la SEC llega hasta el 2T 2026. El 3T 2026 se publicó el 29 de octubre de 2026 y cambia la foto de la caja, así que está metido a mano en `ref_amzn_latest.csv`, con su enlace. Esas cifras (capex, caja, deuda y ventas de AWS y del total) solo se usan en los bloques E, G y H y en los gráficos, y van marcadas como metidas a mano.

**+25 % y +50 %.** +25 % es aproximadamente el capex real de Amazon en los 12 meses a 3T 2026. Amazon dijo que el capex de 2027 sería «bastante más» sin dar cifra, así que +50 % es el extremo de un rango, no un caso central.

## 11. La prueba de Burry (Q14)

En noviembre de 2025, Michael Burry defendió que las grandes plataformas inflan su beneficio alargando la vida útil de los servidores. Q14 pregunta: si estas empresas amortizaran en 4 años en vez de 6, ¿cuánta amortización extra tendrían en los próximos 12 trimestres, en porcentaje del beneficio operativo?

El modelo aplica la vida a todo el capex, incluidos terrenos y edificios, así que aplicarla a todo da un **techo**. El resultado se da como un rango según qué parte del capex son servidores. Los pesos salen del 10-K de 2025 de Amazon, a falta de un desglose comparable para las demás:
- **0,32:** servidores en el stock bruto de activos (límite bajo).
- **0,424:** servidores en las altas brutas de 2025.
- **1,0:** todo el capex (extremo, no realista).

Al lado se listan los efectos declarados de los cambios de vida de cada empresa.

## 12. Comprobaciones y conciliación

Después de cada ejecución corren siete comprobaciones. Cada una devuelve las filas que incumplen una regla y debe devolver 0 filas:

| Comprobación | Regla |
|---|---|
| c01 | Ninguna cifra duplicada después de Q03 |
| c02 | Los cuatro trimestres de Q04 suman la cifra anual (margen del 1 %) |
| c03 | Una cifra por empresa, concepto y trimestre natural |
| c04 | Ventas, capex y amortización trimestrales no negativos desde 2015 |
| c05 | Sin huecos en los conceptos clave, 2015T1-2026T2 |
| c06 | Ninguna variación diaria del precio superior al 40 % (splits ajustados) |
| c07 | Las ventas por segmento de Amazon metidas a mano suman las ventas de la SEC (margen del 0,5 %) |

Además de las comprobaciones, 20 cifras clave (capex, flujo de caja operativo y SBC de cada empresa y año) se compararon a mano con los 10-K: cuadran las 20 ([reconciliation.md](reconciliation.md)).

## 13. Limitaciones principales

- La línea de amortización de Microsoft incluye la amortización de intangibles (Activision desde 2023); la de Alphabet, no.
- Microsoft y Alphabet no publican por separado el principal de los arrendamientos financieros, así que la cobertura ajustada por arrendamientos solo existe para Amazon, Meta y NVIDIA.
- La vida implícita mezcla terrenos, edificios y servidores.
- El muro es bruto: supone que las ventas no crecen. El apartado 10, bloque E, responde cuánto tienen que crecer.
- Los pesos de servidores de Q14 son de Amazon y se aplican a las cuatro.
- El 3T 2026 está metido a mano y queda fuera de las comprobaciones automáticas.
- El análisis usa las cifras reexpresadas de hoy, no lo que se sabía en cada fecha.
- H6 es descriptivo: sin expectativas de los analistas no hay «sorpresa».

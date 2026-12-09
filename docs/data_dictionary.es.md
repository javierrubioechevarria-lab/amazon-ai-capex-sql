# Diccionario de datos

*Versión en inglés: [data_dictionary.md](data_dictionary.md)*

Todas las tablas que crea el pipeline, en el orden en que se construyen, con su granularidad (qué es una fila) y sus columnas. Cómo funciona cada paso está en [methodology.es.md](methodology.es.md). Los nombres de tablas y columnas están en inglés porque son los del código.

## Convenciones

- **Unidades.** Las tablas construidas con datos de la SEC están en **dólares** (`revenue_ttm = 43605000000.0` son 43.600 M$). Las construidas con los datos de Amazon metidos a mano (nota de segmentos, 3T 2026, compromisos) están en **millones de dólares**; sus columnas acaban en `_musd` o se indica abajo.
- **Los ratios** van en decimal: `0.34` es un 34 %.
- **`cal_q`** es el primer día del trimestre natural (`2026-04-01` = 2T 2026). **`q_idx`** es un índice entero de trimestre (año × 4 + trimestre − 1), así que el trimestre siguiente siempre es `q_idx + 1`.
- **`_ttm`** = últimos doce meses, la suma de los cuatro últimos trimestres. **`_yoy`** = crecimiento frente al mismo trimestre del año anterior.
- **Prefijos:** `raw_` datos de la SEC tal como se publican · `ref_` referencia hecha a mano · `q0x_` resultados de exploración de Q01-Q02 · `stg_` / `core_` capas limpias · `mart_` resultados finales, exportados a `outputs/tables/`.

## Conceptos

Los conceptos que se traducen desde las etiquetas XBRL en `ref_tag_map.csv`, y que son las columnas de `core_fact_q`:

| Concepto | Significado | Estado |
|---|---|---|
| `revenue` | Ventas netas | Resultados |
| `operating_income` | Beneficio operativo | Resultados |
| `net_income` | Beneficio neto | Resultados |
| `operating_cash_flow` | Flujo de caja de las operaciones | Flujos de caja |
| `capex` | Compras de inmovilizado material (bruto) | Flujos de caja |
| `depreciation_amortization` | Amortización, tal como aparece en el estado de flujos | Flujos de caja |
| `stock_based_comp` | Compensación en acciones (gasto sin salida de caja que se suma de vuelta) | Flujos de caja |
| `buybacks` | Recompras de acciones | Flujos de caja |
| `dividends` | Dividendos pagados | Flujos de caja |
| `debt_issued` / `debt_repaid` | Deuda a largo plazo emitida y devuelta | Flujos de caja |
| `finance_lease_principal` | Principal devuelto de arrendamientos financieros (solo AMZN, META, NVDA) | Flujos de caja |
| `ppe_net` | Inmovilizado material neto (MSFT incluye los activos por derecho de uso de arrendamientos financieros) | Balance |
| `cash`, `short_term_investments` | Caja y equivalentes; valores negociables | Balance |
| `debt_current`, `debt_noncurrent`, `commercial_paper` | Deuda | Balance |
| `accounts_receivable`, `inventory` | Capital circulante (se usa para NVIDIA en H5) | Balance |

## Capa 1 · Datos en bruto (`sql/00_setup`)

| Tabla | Granularidad | Contenido |
|---|---|---|
| `raw_sub` | Un informe | Tabla `sub` de la SEC: empresa, formulario, periodo, fecha de presentación. Todo texto |
| `raw_num` | Una cifra de un informe | Tabla `num` de la SEC: etiqueta, fecha, duración (`qtrs`), unidad, valor |
| `raw_tag` | Una etiqueta | Tabla `tag` de la SEC: definición de las etiquetas, propias o estándar |
| `raw_pre` | Una línea de un estado financiero | Tabla `pre` de la SEC: estado y texto que ve el lector |
| `raw_prices` | Un ticker y un día | Cierres ajustados (incluido QQQ) |

Cada vista `raw_` añade `source_quarter`, el zip de la SEC del que viene.

## Capa 2 · Referencia (`data/ref/`, hecha a mano)

| Tabla | Granularidad | Columnas |
|---|---|---|
| `ref_company` | Una empresa | `cik`, `ticker`, `name`, `fiscal_year_end_month`, `role` (spender = inversora, supplier = proveedora, control), `verified` |
| `ref_tag_map` | Un concepto, empresa y etiqueta | `concept`, `ticker`, `tag`, `priority` (1 = preferida), `statement` (IS resultados, BS balance, CF flujos), `note` (por qué) |
| `ref_useful_life` | Un cambio de vida declarado | `ticker`, `effective_date`, `asset_class`, `old_life_years`, `new_life_years`, `stated_depreciation_change_usd`, `impact_note`, `source_url`, `verified_in_10k` |
| `ref_amzn_segments` | Un año, segmento y métrica | `year`, `segment` (AWS, NA, INTL, RETAIL, CORP), `metric` (net_sales, operating_income, ppe_additions, depreciation_amortization, finance_lease_additions, ppe_net), `value_musd`, `source_url` |
| `ref_amzn_latest` | Un periodo, ámbito y métrica | `period_end`, `period_type` (quarter, ttm, point, guidance), `scope` (AWS, TOTAL), `metric`, `value_musd`, `source_url`, `note`. El 3T 2026, de la nota de resultados |
| `ref_amzn_commitments` | Un tipo de compromiso | `as_of`, `commitment`, `y2026` … `thereafter`, `total` (millones), `source_url`, `note`. Nota 7 del 10-K de 2025 |

## Capa 3 · Limpieza (Q01-Q05)

| Tabla | Consulta | Granularidad | Contenido |
|---|---|---|---|
| `q01_filings` | Q01 | Un informe de nuestras empresas | Copia de `raw_sub` con tipos: ticker, CIK, `adsh`, formulario, periodo, año y periodo fiscal, fecha de presentación, marca de modificado |
| `q01_universe` | Q01 | Una empresa | Número de informes por tipo, primer y último periodo |
| `q01_duplicate_periods` | Q01 | Una empresa-periodo con más de un informe | Los informes en conflicto |
| `q02_candidates` | Q02 | Una empresa y etiqueta candidata | Etiquetas encontradas en las líneas de capex y amortización, con un texto de ejemplo y fechas de uso |
| `q02_map_usage` | Q02 | Una etiqueta del mapa | En cuántos informes aparece cada etiqueta del mapa (0 = nunca) |
| `stg_fact` | Q03 | Una empresa, concepto, fecha de cierre y duración | La cifra válida única: `ticker`, `concept`, `statement`, `ddate`, `qtrs`, `value`, `priority`, `filed_date`, `adsh`, `tag` |
| `core_fact_fq` | Q04 | Una empresa, concepto y trimestre fiscal | Valor del trimestre suelto, `kind` (flow = flujo, balance = saldo) y el `method` usado (direct, implied_restated, derived) |
| `core_fact_annual` | Q04 | Una empresa, concepto y periodo de 12 meses | Cifras anuales, usadas en Q09 para los años sin trimestres |
| `core_fact_q_long` | Q05 | Una empresa, concepto y trimestre natural | Formato largo |
| `core_fact_q` | Q05 | Una empresa y trimestre natural | Formato ancho: una columna por concepto, más `cal_q`, `q_idx`, `period_end` |

## Capa 4 · Resultados (`mart_`, exportados a `outputs/tables/`)

### Caja y financiación (Q06-Q07)

**`mart_cash`** · una empresa y trimestre natural con 4 trimestres completos · dólares
- Datos de 12 meses: `revenue_ttm`, `operating_income_ttm`, `ocf_ttm`, `capex_ttm`, `dep_ttm`, `sbc_ttm`, `buybacks_ttm`, `dividends_ttm`, `finance_lease_ttm`; `finance_lease_reported` (si la empresa lo publica).
- `capex_intensity` = capex / ventas.
- `cash_coverage` = capex / flujo de caja operativo; `cash_coverage_adj` suma el principal de arrendamientos; `cash_coverage_ex_sbc` usa el flujo de caja operativo menos la SBC.
- `fcf_ttm` = flujo de caja operativo − capex; `fcf_adj_ttm` resta también el principal de arrendamientos; `fcf_after_sbc_ttm` resta la SBC; `fcf_after_shareholders_ttm` resta recompras y dividendos.
- `sbc_pct_revenue`, `net_cash` (caja + inversiones a corto − deuda, al cierre).
- `capex_yoy`, `revenue_yoy`, `ocf_yoy`.

**`mart_sources_uses`** · una empresa, año natural y partida · dólares
- `item` (operating_cash_flow, debt_issued, capex, buybacks, dividends, debt_repaid, finance_lease_principal), `side` (source = fuente, use = uso), `amount`, `share_of_side`.

**`mart_funding_gap`** · una empresa y año · dólares
- `total_uses`, `operating_cash_flow`, `funding_gap` (usos − flujo de caja operativo; por encima de 0 hace falta dinero de fuera), `capex_share_of_uses`, `shareholder_share_of_uses`.

### Amortización (Q08-Q10)

**`mart_dep_trends`** · una empresa y trimestre
- `dep_ttm`, `capex_ttm`, `revenue_ttm`, `operating_income_ttm`, `dep_to_capex`, `dep_to_revenue`, `operating_margin`, `dep_yoy`, `revenue_yoy`, `dep_minus_revenue_growth` (por encima de 0, presión sobre el margen), `useful_life_change` (texto, solo en los trimestres con un cambio declarado).

**`mart_capex_series`** · una empresa y trimestre fiscal desde 2007
- `capex` (trimestral, o anual / 4), `capex_source` (cuál de los dos), `dep_reported`, `cal_q`, `q_idx`.

**`mart_dep_fit`** · una empresa, retraso y vida probados
- `lag_q`, `life_q`, `life_years`, `n_quarters` comparados, `mape` (error porcentual absoluto medio), `bias` (por encima de 0, el modelo sobreestima).

**`mart_amzn_dep_fit_annual`** · las mismas columnas, solo Amazon, calibrada por años frente a la amortización del inmovilizado.

**`mart_implied_life`** · una empresa
- El mejor `lag_q`, `life_q`, `life_years`, `mape`, `bias`; `calibration_basis` (con qué se calibró); `n_near_best` (combinaciones a menos de 1 punto del mejor error) y su rango de vidas y retrasos.

**`mart_dep_model`** · una empresa y trimestre: `dep_reported` frente a `dep_model` con los parámetros elegidos.

**`mart_dep_projection`** · una empresa, escenario, supuesto de vida y trimestre de −3 a +8 (`horizon`): `dep_model`.

**`mart_dep_wall`** · una empresa, escenario y supuesto de vida
- `scenario` (stop_today = parar hoy, flat_run_rate = seguir igual), `life_case` (implied, implied_minus_1y, implied_plus_1y, fixed_4y, fixed_6y, common_lag1y_6y).
- `dep_last4_model`, `dep_next4_model` (año 1), `dep_year2_model`, `dep_growth_year2`.
- `wall_pct_operating_income` (el muro), `wall_pct_revenue` (en puntos de margen).

**`mart_life_choice`** · una empresa: `dep_last4_if_4y`, `dep_last4_if_6y`, `extra_dep_4y_vs_6y`, `life_choice_pct_opinc`.

### Retorno, NVIDIA, mercado y ranking (Q11-Q12)

**`mart_returns`** · una empresa y trimestre
- `revenue_increase_yoy`, `incr_rev_per_capex_lag4` / `lag8` / `lag12` (ventas nuevas por dólar de capex de K trimestres antes), `incr_opinc_per_capex_lag8`, `asset_turnover`, `operating_margin`.

**`mart_nvda_series`** · un trimestre natural
- `capex_big4` (tienen que estar las cuatro), `capex_big4_yoy`, `nvda_revenue`, `nvda_revenue_yoy`, `nvda_days_receivable`, `nvda_days_inventory_proxy`.

**`mart_nvda_mirror`** · un retraso de −4 a +4 (negativo = NVIDIA va por delante)
- `n_pairs`, `corr_levels` (engañosa: las dos suben), `corr_growth` (la que cuenta).

**`mart_market_events`** · un informe
- `pre_date`, `post_date`, `stock_return`, `qqq_return`, `abnormal_return` (acción − QQQ), `capex_yoy`, `revenue_yoy`, `capex_minus_revenue_growth`, `capex_runs_ahead`.

**`mart_market_summary`** · una empresa: rentabilidad anormal media cuando el capex va por delante y cuando no, recuentos y `corr_abn_vs_gap`.

**`mart_scorecard_robustness`** · una empresa, escenario y supuesto de vida (8 casos)
- Las tres alertas (`cash_coverage`, `wall_pct_operating_income`, `incr_rev_per_capex_lag8`), sus puestos, `exposure_score` (suma de puestos) y `exposure_rank` (1 = la más expuesta).

**`mart_scorecard`** · una empresa: el caso principal, más `best_rank_any_case`, `worst_rank_any_case`, `n_cases_most_exposed` y `rank_is_robust` (mismo puesto en los 8).

### Amazon (Q13)

Las cantidades están en **millones de dólares**, salvo `mart_amzn_levers`, que sale del modelo del pipeline y está en dólares.

**`mart_aws_segments`** · un año, 2018-2025
- Ventas, beneficio operativo, altas y amortización de AWS y del comercio (Norteamérica + Internacional); totales; `aws_fl_additions`, `retail_fl_additions` (altas por arrendamiento financiero).
- Pesos: `aws_share_additions`, `aws_share_sales`, `aws_share_opinc`. Ratios: `aws_op_margin`, `aws_dep_to_sales`, `aws_additions_to_dep` (por encima de 1, la base de activos crece), `aws_asset_turnover`, tasas de crecimiento, `retail_op_margin`, `retail_additions_to_dep`.

**`mart_amzn_life_changes`** · un cambio de vida: fechas, vidas, `profit_effect_musd` (positivo, sube el beneficio operativo), `pct_of_total_opinc`, `pct_of_aws_opinc`, nota y fuente.

**`mart_amzn_levers`** · un ritmo de inversión y supuesto de vida · dólares
- `pace_case` (stop, cut_50pct, cut_25pct, flat, up_25pct, up_50pct), `multiplier`, `life_case`, `scope`.
- `capex_next_year`, `fcf_next_year`, `cash_freed_vs_flat`, `dep_increase_year2`, `wall_pct_operating_income`, `dep_increase_attrib_aws`, `wall_pct_aws_opinc_2025`.

**`mart_aws_incremental_return`** · un año: `aws_new_sales`, altas de AWS de 1 y 2 años antes, `new_sales_per_capex_lag1`, `lag2`, `new_opinc_per_capex_lag1`.

**`mart_amzn_growth_needed`** · un ritmo, supuesto de vida y ámbito (`Amazon total`, `AWS attributed`) · millones
- `dep_increase_musd`, `ebitda_margin` (2025), `new_sales_needed_musd`, `growth_needed_2y` (acumulado), `growth_needed_per_year`, `growth_actual_2025`, `growth_actual_ttm_q3_2026` (a mano, los dos ámbitos), `headroom_latest` (último crecimiento real − crecimiento necesario).

**`mart_amzn_finance_leases`** · un año: altas de AWS y del comercio, la parte por arrendamiento financiero y su peso.

**`mart_amzn_latest_cash`** · una fila, 12 meses a 3T 2026 · millones
- `ocf_ttm`, `capex_gross_ttm`, `capex_net_ttm`, `cash_coverage_gross`, `cash_coverage_net`, `cash_coverage_q2_2026_pipeline` (la misma métrica en el pipeline, para comparar).
- `fcf_gross_def`, `fcf_amazon_def` (definición de Amazon), `fcf_amazon_ttm_prev`, `fcf_gross_q2_2026_pipeline`.
- `net_debt_issued_ttm`, `ltd_dec_2025`, `ltd_sep_2026`, `ltd_change_9m`, `cash_change_9m`.

**`mart_amzn_commitments`** · un tipo de compromiso, más una fila de total · millones: `y2026`, `y2027`, `total`, `y2027_pct_of_capex_ttm`.

### Prueba de Burry (Q14)

**`mart_burry_test`** · un caso de peso de servidores y empresa, más una fila de total por caso (`ticker` vacío) · dólares
- `share_case` (share_stock_2025, share_flow_2025, all_capex), `server_share`, `extra_dep_12q` (amortización extra en 12 trimestres con 4 años de vida en vez de 6), `pct_opinc_3y`, `extra_dep_all_capex`.

**`mart_declared_changes`** · un cambio de vida declarado, todas las empresas: vidas, `profit_effect_musd`, `verified_in_10k` (`yes` = leído en el 10-K, `no` = solo prensa), nota y fuente.

## Comprobaciones (`sql/99_checks/`)

No son tablas: cada comprobación es una consulta que debe devolver 0 filas. La lista está en [methodology.es.md](methodology.es.md#12-comprobaciones-y-conciliación).

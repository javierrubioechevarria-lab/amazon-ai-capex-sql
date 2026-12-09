# Data dictionary

*Spanish version: [data_dictionary.es.md](data_dictionary.es.md)*

Every table the pipeline creates, in the order it is built, with its grain (what one row is) and its columns. How each step works is in [methodology.md](methodology.md).

## Conventions

- **Units.** Tables built from SEC data hold **US dollars** (`revenue_ttm = 43605000000.0` means USD 43.6 bn). Tables built from Amazon's hand-entered data (segment note, Q3 2026, commitments) hold **millions of US dollars**; their columns end in `_musd` or say so below.
- **Ratios** are decimals: `0.34` means 34 %.
- **`cal_q`** is the first day of the calendar quarter (`2026-04-01` = Q2 2026). **`q_idx`** is an integer quarter index (year × 4 + quarter − 1), so the next quarter is always `q_idx + 1`.
- **`_ttm`** = trailing twelve months, the sum of the last four quarters. **`_yoy`** = growth against the same quarter one year earlier.
- **Prefixes:** `raw_` SEC data as published · `ref_` hand-built reference · `q0x_` exploration outputs of Q01-Q02 · `stg_` / `core_` cleaned layers · `mart_` final results, exported to `outputs/tables/`.

## Concepts

The concepts mapped from XBRL tags in `ref_tag_map.csv`, and the columns of `core_fact_q`:

| Concept | Meaning | Statement |
|---|---|---|
| `revenue` | Net sales | Income |
| `operating_income` | Operating income | Income |
| `net_income` | Net income | Income |
| `operating_cash_flow` | Net cash from operating activities | Cash flow |
| `capex` | Purchases of property and equipment (gross) | Cash flow |
| `depreciation_amortization` | Depreciation and amortization, as in the cash flow statement | Cash flow |
| `stock_based_comp` | Stock-based compensation (non-cash expense added back) | Cash flow |
| `buybacks` | Repurchases of common stock | Cash flow |
| `dividends` | Dividends paid | Cash flow |
| `debt_issued` / `debt_repaid` | Proceeds from and repayments of long-term debt | Cash flow |
| `finance_lease_principal` | Principal repayments of finance leases (AMZN, META, NVDA only) | Cash flow |
| `ppe_net` | Property and equipment, net (MSFT includes finance-lease right-of-use assets) | Balance sheet |
| `cash`, `short_term_investments` | Cash and equivalents; marketable securities | Balance sheet |
| `debt_current`, `debt_noncurrent`, `commercial_paper` | Debt | Balance sheet |
| `accounts_receivable`, `inventory` | Working capital (used for NVIDIA in H5) | Balance sheet |

## Layer 1 · Raw (`sql/00_setup`)

| Table | Grain | Content |
|---|---|---|
| `raw_sub` | One filing | SEC `sub` table: company, form, period, filing date. All text |
| `raw_num` | One number in one filing | SEC `num` table: tag, date, duration (`qtrs`), unit, value |
| `raw_tag` | One tag | SEC `tag` table: tag definitions, custom or standard |
| `raw_pre` | One line in one statement | SEC `pre` table: statement and the label the reader sees |
| `raw_prices` | One ticker and day | Adjusted closes (including QQQ) |

Each `raw_` view adds `source_quarter`, the SEC zip it came from.

## Layer 2 · Reference (`data/ref/`, hand-built)

| Table | Grain | Columns |
|---|---|---|
| `ref_company` | One company | `cik`, `ticker`, `name`, `fiscal_year_end_month`, `role` (spender, supplier, control), `verified` |
| `ref_tag_map` | One concept, company and tag | `concept`, `ticker`, `tag`, `priority` (1 = preferred), `statement` (IS, BS, CF), `note` (why) |
| `ref_useful_life` | One declared life change | `ticker`, `effective_date`, `asset_class`, `old_life_years`, `new_life_years`, `stated_depreciation_change_usd`, `impact_note`, `source_url`, `verified_in_10k` |
| `ref_amzn_segments` | One year, segment and metric | `year`, `segment` (AWS, NA, INTL, RETAIL, CORP), `metric` (net_sales, operating_income, ppe_additions, depreciation_amortization, finance_lease_additions, ppe_net), `value_musd`, `source_url` |
| `ref_amzn_latest` | One period, scope and metric | `period_end`, `period_type` (quarter, ttm, point, guidance), `scope` (AWS, TOTAL), `metric`, `value_musd`, `source_url`, `note`. Q3 2026, from the earnings release |
| `ref_amzn_commitments` | One type of commitment | `as_of`, `commitment`, `y2026` … `thereafter`, `total` (millions), `source_url`, `note`. Note 7, 2025 10-K |

## Layer 3 · Cleaning (Q01-Q05)

| Table | Query | Grain | Content |
|---|---|---|---|
| `q01_filings` | Q01 | One filing of our companies | Typed copy of `raw_sub`: ticker, CIK, `adsh`, form, period, fiscal year and period, filing date, amended flag |
| `q01_universe` | Q01 | One company | Number of filings by type, first and last period |
| `q01_duplicate_periods` | Q01 | One company-period with more than one filing | The conflicting filings |
| `q02_candidates` | Q02 | One company and candidate tag | Tags found on capex and depreciation lines, with an example label and dates of use |
| `q02_map_usage` | Q02 | One tag in the map | In how many filings each mapped tag appears (0 = never used) |
| `stg_fact` | Q03 | One company, concept, period end and duration | The single valid figure: `ticker`, `concept`, `statement`, `ddate`, `qtrs`, `value`, `priority`, `filed_date`, `adsh`, `tag` |
| `core_fact_fq` | Q04 | One company, concept and fiscal quarter | Single-quarter value, `kind` (flow, balance) and the `method` used (direct, implied_restated, derived) |
| `core_fact_annual` | Q04 | One company, concept and 12-month period | Annual figures, used in Q09 for years without quarters |
| `core_fact_q_long` | Q05 | One company, concept and calendar quarter | Long format |
| `core_fact_q` | Q05 | One company and calendar quarter | Wide format: one column per concept, plus `cal_q`, `q_idx`, `period_end` |

## Layer 4 · Results (`mart_`, exported to `outputs/tables/`)

### Cash and funding (Q06-Q07)

**`mart_cash`** · one company and calendar quarter with 4 complete quarters · USD
- Inputs over 12 months: `revenue_ttm`, `operating_income_ttm`, `ocf_ttm`, `capex_ttm`, `dep_ttm`, `sbc_ttm`, `buybacks_ttm`, `dividends_ttm`, `finance_lease_ttm`; `finance_lease_reported` (whether the company reports it).
- `capex_intensity` = capex / revenue.
- `cash_coverage` = capex / operating cash flow; `cash_coverage_adj` adds lease principal; `cash_coverage_ex_sbc` uses operating cash flow minus SBC.
- `fcf_ttm` = operating cash flow − capex; `fcf_adj_ttm` also subtracts lease principal; `fcf_after_sbc_ttm` subtracts SBC; `fcf_after_shareholders_ttm` subtracts buybacks and dividends.
- `sbc_pct_revenue`, `net_cash` (cash + short-term investments − debt, period end).
- `capex_yoy`, `revenue_yoy`, `ocf_yoy`.

**`mart_sources_uses`** · one company, calendar year and item · USD
- `item` (operating_cash_flow, debt_issued, capex, buybacks, dividends, debt_repaid, finance_lease_principal), `side` (source, use), `amount`, `share_of_side`.

**`mart_funding_gap`** · one company and year · USD
- `total_uses`, `operating_cash_flow`, `funding_gap` (uses − operating cash flow; above 0, outside money is needed), `capex_share_of_uses`, `shareholder_share_of_uses`.

### Depreciation (Q08-Q10)

**`mart_dep_trends`** · one company and quarter
- `dep_ttm`, `capex_ttm`, `revenue_ttm`, `operating_income_ttm`, `dep_to_capex`, `dep_to_revenue`, `operating_margin`, `dep_yoy`, `revenue_yoy`, `dep_minus_revenue_growth` (above 0, pressure on margin), `useful_life_change` (text, only in quarters with a declared change).

**`mart_capex_series`** · one company and fiscal quarter since 2007
- `capex` (quarterly, or annual / 4), `capex_source` (which of the two), `dep_reported`, `cal_q`, `q_idx`.

**`mart_dep_fit`** · one company, lag and life tested
- `lag_q`, `life_q`, `life_years`, `n_quarters` compared, `mape` (mean absolute percentage error), `bias` (above 0, the model overestimates).

**`mart_amzn_dep_fit_annual`** · same columns, Amazon only, calibrated by year against property and equipment depreciation.

**`mart_implied_life`** · one company
- The best `lag_q`, `life_q`, `life_years`, `mape`, `bias`; `calibration_basis`; `n_near_best` (combinations within 1 point of the best error) and their range of lives and lags.

**`mart_dep_model`** · one company and quarter: `dep_reported` against `dep_model` with the chosen parameters.

**`mart_dep_projection`** · one company, scenario, life assumption and quarter from −3 to +8 (`horizon`): `dep_model`.

**`mart_dep_wall`** · one company, scenario and life assumption
- `scenario` (stop_today, flat_run_rate), `life_case` (implied, implied_minus_1y, implied_plus_1y, fixed_4y, fixed_6y, common_lag1y_6y).
- `dep_last4_model`, `dep_next4_model` (year 1), `dep_year2_model`, `dep_growth_year2`.
- `wall_pct_operating_income` (the wall), `wall_pct_revenue` (in margin points).

**`mart_life_choice`** · one company: `dep_last4_if_4y`, `dep_last4_if_6y`, `extra_dep_4y_vs_6y`, `life_choice_pct_opinc`.

### Return, NVIDIA, market and ranking (Q11-Q12)

**`mart_returns`** · one company and quarter
- `revenue_increase_yoy`, `incr_rev_per_capex_lag4` / `lag8` / `lag12` (new revenue per dollar of capex K quarters earlier), `incr_opinc_per_capex_lag8`, `asset_turnover`, `operating_margin`.

**`mart_nvda_series`** · one calendar quarter
- `capex_big4` (all four must be present), `capex_big4_yoy`, `nvda_revenue`, `nvda_revenue_yoy`, `nvda_days_receivable`, `nvda_days_inventory_proxy`.

**`mart_nvda_mirror`** · one lag from −4 to +4 (negative = NVIDIA leads)
- `n_pairs`, `corr_levels` (misleading: both rise), `corr_growth` (the one that counts).

**`mart_market_events`** · one filing
- `pre_date`, `post_date`, `stock_return`, `qqq_return`, `abnormal_return` (stock − QQQ), `capex_yoy`, `revenue_yoy`, `capex_minus_revenue_growth`, `capex_runs_ahead`.

**`mart_market_summary`** · one company: average abnormal return when capex runs ahead and otherwise, counts, and `corr_abn_vs_gap`.

**`mart_scorecard_robustness`** · one company, scenario and life assumption (8 cases)
- The three alerts (`cash_coverage`, `wall_pct_operating_income`, `incr_rev_per_capex_lag8`), their ranks, `exposure_score` (sum of ranks) and `exposure_rank` (1 = most exposed).

**`mart_scorecard`** · one company: the main case, plus `best_rank_any_case`, `worst_rank_any_case`, `n_cases_most_exposed` and `rank_is_robust` (same position in all 8).

### Amazon (Q13)

Amounts are in **millions of USD**, except `mart_amzn_levers`, which comes from the pipeline model and is in USD.

**`mart_aws_segments`** · one year, 2018-2025
- AWS and retail (North America + International) sales, operating income, additions, depreciation; totals; `aws_fl_additions`, `retail_fl_additions` (finance-lease additions).
- Shares: `aws_share_additions`, `aws_share_sales`, `aws_share_opinc`. Ratios: `aws_op_margin`, `aws_dep_to_sales`, `aws_additions_to_dep` (above 1, the asset base grows), `aws_asset_turnover`, growth rates, `retail_op_margin`, `retail_additions_to_dep`.

**`mart_amzn_life_changes`** · one life change: dates, lives, `profit_effect_musd` (positive raises operating income), `pct_of_total_opinc`, `pct_of_aws_opinc`, note and source.

**`mart_amzn_levers`** · one investment pace and life assumption · USD
- `pace_case` (stop, cut_50pct, cut_25pct, flat, up_25pct, up_50pct), `multiplier`, `life_case`, `scope`.
- `capex_next_year`, `fcf_next_year`, `cash_freed_vs_flat`, `dep_increase_year2`, `wall_pct_operating_income`, `dep_increase_attrib_aws`, `wall_pct_aws_opinc_2025`.

**`mart_aws_incremental_return`** · one year: `aws_new_sales`, AWS additions 1 and 2 years earlier, `new_sales_per_capex_lag1`, `lag2`, `new_opinc_per_capex_lag1`.

**`mart_amzn_growth_needed`** · one pace, life assumption and scope (`Amazon total`, `AWS attributed`) · millions
- `dep_increase_musd`, `ebitda_margin` (2025), `new_sales_needed_musd`, `growth_needed_2y` (cumulative), `growth_needed_per_year`, `growth_actual_2025`, `growth_actual_ttm_q3_2026` (hand-entered, both scopes), `headroom_latest` (latest actual growth − growth needed).

**`mart_amzn_finance_leases`** · one year: AWS and retail additions, the part through finance leases and its share.

**`mart_amzn_latest_cash`** · one row, 12 months to Q3 2026 · millions
- `ocf_ttm`, `capex_gross_ttm`, `capex_net_ttm`, `cash_coverage_gross`, `cash_coverage_net`, `cash_coverage_q2_2026_pipeline` (same metric from the pipeline, for comparison).
- `fcf_gross_def`, `fcf_amazon_def` (Amazon's definition), `fcf_amazon_ttm_prev`, `fcf_gross_q2_2026_pipeline`.
- `net_debt_issued_ttm`, `ltd_dec_2025`, `ltd_sep_2026`, `ltd_change_9m`, `cash_change_9m`.

**`mart_amzn_commitments`** · one type of commitment, plus a total row · millions: `y2026`, `y2027`, `total`, `y2027_pct_of_capex_ttm`.

### Burry test (Q14)

**`mart_burry_test`** · one server-share case and company, plus a total row per case (`ticker` empty) · USD
- `share_case` (share_stock_2025, share_flow_2025, all_capex), `server_share`, `extra_dep_12q` (extra depreciation over 12 quarters with 4-year instead of 6-year lives), `pct_opinc_3y`, `extra_dep_all_capex`.

**`mart_declared_changes`** · one declared life change, all companies: lives, `profit_effect_musd`, `verified_in_10k` (`yes` = read in the 10-K, `no` = press only), note and source.

## Checks (`sql/99_checks/`)

Not tables: each check is a query that must return 0 rows. The list is in [methodology.md](methodology.md#12-checks-and-reconciliation).

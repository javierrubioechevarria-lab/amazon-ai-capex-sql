# Figures register / Registro de cifras

Every number that appears in the slides or the README has a row here, with its source and how it was checked.
Status:
- **SEC-calc**: computed by a query from SEC data. It is reproducible, but has not been checked by hand against the 10-K.
- **10-K**: copied from a 10-K, with the link in the ref table. Still to be checked by hand.
- **Verified**: checked by hand against the source document (docs/reconciliation.md).
- **Press**: from a secondary source. Do not use it until it is verified, or drop it.
- **Pending run**: none left (run_all confirmed all figures on 29-11-2026).

Scope tags:
- [Total] is Amazon consolidated or the peer.
- [AWS] is the AWS segment as published.
- [AWS-attr] is an allocation by the AWS share of additions. It is not a published figure.

## Base data

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 0 | Capex, OCF and SBC, latest fiscal year, six companies (sum of 4 pipeline quarters) | 20 of 20 match the 10-K exactly | Total | Q06 mart_cash | 10-Ks | Verified |

## Ranking and model

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 1 | Amazon most exposed | 8 of 8 robustness cases | Total | Q12 mart_scorecard | SEC | SEC-calc |
| 2 | Apple least exposed (control) | 8 of 8 | Total | Q12 | SEC | SEC-calc |
| 3 | Amazon implied life | 8 y, lag 0, MAPE 14 %, near-best 7.5–9 y (annual calibration vs segment PP&E depreciation 2021–2025) | Total | Q09 mart_implied_life | 10-K segments | SEC-calc |
| 4 | MSFT / GOOGL / META implied lives | 6 y / 14 y / 9.5 y (META poorly identified 6.5–10.5) | Total | Q09 | SEC | SEC-calc |
| 5 | Delay D grid | 0–12 quarters, lag+life ≤ 56 | — | Q09 | — | Design |

## Amazon cash (latest TTM)

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 6 | Capex / OCF | 107 % (173.0 / 161.4 bn) | Total | Q06 mart_cash | SEC | SEC-calc |
| 7 | FCF after shareholders | −11.6 bn | Total | Q06 | SEC | SEC-calc |
| 8 | Capex intensity | 22 % | Total | Q06 | SEC | SEC-calc |
| 9 | SBC, TTM to Q2 2026 (FY2025 annual SBC of all six verified, docs/reconciliation.md) | 19.3 bn; FCF −11.6 → −30.9 bn ex-SBC; coverage 107 % → 122 % ex-SBC (META SBC = 11 % of revenue) | Total | Q06 sbc_ttm, fcf_after_sbc_ttm, cash_coverage_ex_sbc | SEC | SEC-calc |
| 10 | Capex-adjusted (with lease principal) | proxy of cash out, not of new capacity | Total | Q06 cash_coverage_adj | SEC | Label only |

## AWS (10-K segment note)

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 11 | AWS share of 2025 additions | 68 % (96,496 / 142,352 musd) | AWS | Q13 mart_aws_segments | 10-K 2025 | Verified |
| 12 | AWS asset turnover | 1.65 (2021) → 0.86 (2025) | AWS | Q13 | 10-K | 10-K |
| 13 | AWS share of operating income / sales 2025 | 57 % / 18 % | AWS | Q13 | 10-K 2025 | 10-K |
| 14 | AWS new sales per dollar of prior-year additions | 1.02 (2021) → 0.40 (2025); new op. income per dollar 0.11 (2025) | AWS | Q13 mart_aws_incremental_return | 10-K | 10-K |
| 15 | AWS finance-lease share of additions | 86 % (2018), 81 % (2019), 16 % (2021), ≤1 % (2022–24), 2 % (2025) | AWS | Q13 mart_amzn_finance_leases | 10-K footnotes (FY2020, FY2021, FY2024, FY2025) | Verified |

## Depreciation wall and levers

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 16 | Wall, flat pace (common / implied) | +42.8 / +40.5 bn = 46 % / 43 % of op. income | Total | Q13 mart_amzn_levers | Model | SEC-calc |
| 17 | Wall attributed to AWS | ~28.1 bn = 62 % of AWS 2025 op. income | AWS-attr | Q13 | Model + 10-K | SEC-calc |
| 18 | Cut 50 % | frees 86.5 bn/yr; wall still +37.4 / +25.6 bn | Total | Q13 | Model | SEC-calc |
| 19 | Growth needed to absorb wall (common) | Total 35 % in 2 y (16.2 %/yr) vs 12.4 % actual; AWS-attr 42 % (19.1 %/yr) vs 19.7 % actual (headroom +0.6 pt) | Total / AWS-attr | Q13 mart_amzn_growth_needed | Model + 10-K | SEC-calc |

## Useful-life changes (declared)

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 20 | Amazon 2020 extension | −2.7 bn depreciation (2.0 bn net income); 11.8 % of op. income | Total | Q13 mart_amzn_life_changes | 10-K 2020 | Verified |
| 21 | Amazon 2022 / 2024 / 2025 | −3.1 (anticipated) / −3.2 / +1.4 bn (2025 actual; 0.7 was the 2024 forecast) = −1.8 % of 2025 op. income, −3.1 % of AWS | Total | Q13 | 10-K | Verified |
| 22 | MSFT, GOOGL, META changes | MSFT FY2021 +2.7 bn op. income, FY2023 +3.7 bn; GOOGL 2021 −2.6 bn depreciation, 2023 −3.9 bn; META 2022 −0.86 bn, 2025 −2.92 bn | Total | Q14 mart_declared_changes | 10-Ks (GOOGL 2021: Q4 2021 earnings release) | Verified (GOOGL 2021: release) |

## Burry test

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 23 | Extra depreciation, 12 quarters, 4 y vs 6 y, four companies | 58.3 bn (4.0 %) / 77.2 bn (5.3 %) / 182.1 bn (12.6 %) for server share 0.32 / 0.424 / 1.0; Amazon alone 17.3 / 22.9 / 54.1 bn (6.2 / 8.2 / 19.2 %) | Total | Q14 mart_burry_test | Model | SEC-calc |
| 24 | Server share stock / flow (Amazon 2025) | 172,492 / 534,098; 59,336 / 140,043 | Total | Q14 constants | 10-K 2025 PP&E note | 10-K |
| 25 | Burry claim | 176 bn understated 2026–2028 for 5 companies incl. Oracle; earnings overstated in 2028 by ~27 % (Oracle) and ~21 % (Meta). NOT "20 % of combined earnings" | — | Q14 header | X post via Fortune / Business Insider | Press (consistent across sources; original post not readable): cite as "según recoge la prensa" |

## Other

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 26 | NVIDIA lead | revenue growth leads hyperscaler capex growth by ~3 quarters (corr 0.51) | — | Q11 mart_nvda_mirror | SEC | SEC-calc (annex) |
| 27 | Alphabet funding gap 2023–2025 | +3.6 / +9.5 / +14.9 bn | Total | Q07 mart_funding_gap | SEC | SEC-calc |
| 28 | MSFT finance-lease PP&E net FY2025 | 44,015 musd (included in PP&E net) | Total | tag map note | 10-K FY2025 leases note | 10-K |

## Q3 2026 (by hand, Amazon earnings release of 29-10-2026; data/ref/ref_amzn_latest.csv)

| # | Figure | Value | Scope | Query / table | Source | Status |
|---|---|---|---|---|---|---|
| 29 | Cash coverage, TTM Q3 2026 | 127.9 % gross (215,192 / 168,300); 125.2 % net (210,657 / 168,300) | Total | Q13 mart_amzn_latest_cash | Q3 2026 release | Verified (release); run 30-11-2026 |
| 30 | Free cash flow (Amazon definition) | −42,357 TTM Q3 2026 vs +14,788 a year earlier | Total | Q13-G | Q3 2026 release | Verified (release) |
| 31 | Long-term debt | 65,648 (Dec 2025) → 173,125 (Sep 2026); LTD issued TTM 130,027; net debt issuance ~126,153 | Total | Q13-G | Q3 2026 release | Verified (release) |
| 32 | AWS growth | Q3 2026 +39.3 % (45,984); TTM 161,382 vs 121,932 = +32.4 %; backlog 578 bn (call) | AWS | Q13-E | Q3 2026 release; backlog from press reports of the call | Verified (release); backlog: press |
| 33 | AWS new sales per $ of prior-year additions, TTM Q3 2026 | 39,450 / 96,496 = 0.41 | AWS | arithmetic | release + 10-K 2025 | Computed by hand |
| 34 | Off-balance commitments due 2027 | 19,615 (leases not commenced 9,103; purchase obligations 8,934; other 1,578) | Total | Q13-H mart_amzn_commitments | 10-K 2025 Note 7 | Verified (10-K); run 30-11-2026 |
| 35 | Capex guidance | 2026 ~220 bn; 2027 "meaningfully more" (no figure) | Total | ref_amzn_latest | Q3 2026 release / call | Verified (release) |
| 36 | Annual revenue growth needed over 2 years to absorb the wall | AWS-attributed: flat 18.2–19.1 %, +25 % 20.2–21.2 %, +50 % 21.3–24.2 % vs actual TTM 32.4 % (headroom 8–14 pts). Amazon total: 15.4–16.2 %, 17.2–18.0 %, 18.1–20.6 % vs actual TTM 15.4 % (12.4 % in 2025): on the edge at a flat pace, 2–3 pts short at the current pace | Total / AWS-attr | Q13-E mart_amzn_growth_needed | Model; EBITDA margin 2025 (AWS 52 %, Amazon 17 %) | Run 30-11-2026 |
| 37 | Depreciation wall, year 2, % of operating income | Common life / implied 8 y: stop 34/11, −50 % 40/27, −25 % 43/35, flat 46/43, +25 % 49/51, +50 % 51/59. Cash freed per year vs flat: 173, 87, 43, 0, −43, −87 bn | Total | Q13-C | Model (cohorts) | Run 30-11-2026 |
| 38 | Amazon total net sales, TTM to Q3 2026 | 797,455 vs 691,330 M$ (+15.4 %); Q3 2026 201,944 vs Q3 2025 180,169 | Total | ref_amzn_latest (hand-entered) | Q3 2026 earnings release, supplemental financial information | Verified (release) |

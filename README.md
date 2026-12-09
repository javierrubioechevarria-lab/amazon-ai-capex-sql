# AI Capex: is Amazon investing too early?

*[Leer en español](README.es.md)*

**Answer, in two parts.**
- **On profit, no.** AWS revenue grew 32 % over the 12 months to Q3 2026, faster than the depreciation that its AI investment will add.
- **On cash, yes.** Amazon spends 28 % more on capex than it generates from operations, and it now covers the gap with debt: long-term debt rose by USD 107.5 bn in nine months.

A consulting-style case built in SQL (DuckDB) on SEC filings:
- **Client:** Amazon's board.
- **Peers:** Microsoft, Alphabet and Meta.
- **References:** NVIDIA, as the supplier, and Apple, as the control.

> Status: analysis complete, last run 30-11-2026 with Q3 2026 data. Every figure, with its source and status, is in [`docs/figures_register.md`](docs/figures_register.md); how it is built, in [`docs/methodology.md`](docs/methodology.md); every table and column, in [`docs/data_dictionary.md`](docs/data_dictionary.md).

## Key findings

| # | Finding | Figure | Source |
|---|---|---|---|
| 1 | Amazon is the most exposed of the four spenders | Ranked first in all 8 robustness cases; Apple (control) ranks last | SEC data, Q12 |
| 2 | Capex exceeds operating cash flow | Gross capex / OCF: 107 % (TTM Q2 2026) → 128 % (TTM Q3 2026) | SEC, Q06; Q3 by hand |
| 3 | The gap is now debt-funded | FCF of −USD 42.4 bn (Amazon's definition); long-term debt up from 65.6 to 173.1 bn (Dec 2025 → Sep 2026) | Amazon Q3 2026 release |
| 4 | AWS revenue is accelerating | +39.3 % in Q3 2026; +32.4 % over 12 months; backlog of USD 578 bn | Amazon Q3 2026 release |
| 5 | Return per dollar has not improved yet | New AWS revenue per dollar invested the year before: 1.02 (2021) → 0.40 (2025) → 0.41 (12 months to Q3 2026) | 10-K segment note, Q13 |
| 6 | Burry's figure needs almost all capex to be servers | 4-year vs 6-year lives cost the four companies 4–5 % of 3-year operating income with realistic server shares, and 12.6 % only if all capex were servers. Burry's figure, as reported in the press, is USD 176 bn and also includes Oracle | Q14 |
| 7 | Little of 2027 spending is contractually locked in | Off-balance-sheet commitments falling due in 2027 total USD 19.6 bn, against USD 215 bn of capex over the last 12 months | 10-K 2025, Note 7 |
| 8 | AWS can absorb the wall; Amazon as a whole falls slightly short | Depreciation rises by 49–51 % of operating income in two years at the current pace (+25 %). To absorb it AWS needs 18–24 % annual growth and grows 32 % (8–14 pts of headroom); Amazon as a whole grows 15.4 % over the same 12 months and needs 15–16 % at a flat pace and 17–18 % at the current pace (2–3 pts short) | Q13-C, Q13-E |

![Cash coverage: capex as a share of operating cash flow, 2019-2026](outputs/charts/en/01_cash_coverage.png)

![Revenue growth needed to absorb the depreciation wall, AWS vs Amazon total](outputs/charts/en/06_growth_needed.png)

**Recommendation (this analysis's proposal):** keep investing, with a phased brake agreed in advance. Four signals would trigger it:
1. Backlog converting into revenue.
2. Return on new capacity.
3. Debt funding of negative free cash flow.
4. Customer concentration. Amazon does not publish this, so it has to be requested.

## Data

- **SEC Financial Statement Data Sets** (`sub`, `num`, `tag`, `pre`), 2009 Q1 to 2026 Q2, for six companies. Google Inc (CIK 1288776) is included so Alphabet's history goes back before 2015.
- **Q3 2026 by hand.** The 10-Q filed in October enters the SEC's Q4 zip in January, so the Q3 figures come from Amazon's earnings release ([`data/ref/ref_amzn_latest.csv`](data/ref/ref_amzn_latest.csv)), each row with its link. The cut-off is documented in [`docs/decision_log.md`](docs/decision_log.md).
- **Hand-built reference tables** in `data/ref/`, each row with its source URL. They cover:
  - Amazon's segment note, 2018–2025.
  - Finance-lease additions.
  - Useful-life changes, verified in the 10-Ks.
  - Commitments (Note 7).

## Method

```
SEC zips ─► 03 clean facts ─► 04 quarterize ─► 05 calendar quarters ─► 06–08 cash, sources & uses, depreciation trends
                                                         │
                                                         └► 09 cohort depreciation model ─► 10 depreciation wall ─► 12 ranking
                                                            11 returns / NVIDIA ─────────────────────────────────┘
13 Amazon case (AWS vs retail, levers, growth needed, funding, commitments) · 14 Burry test
```

- **Quarterization:**
  - Quarter = YTD(t) − YTD(t−1), using the same filing's restated YTD where one exists.
  - Fiscal years are mapped to calendar quarters.
- **Cohort model:** each quarter of capex is depreciated after a construction lag *D* over a life *L*.
  - *D* and *L* are calibrated against reported depreciation (MAPE from 2021). Amazon is calibrated annually against segment PP&E depreciation.
  - The near-best range of (*D*, *L*) combinations is reported, not just the best fit.
- **Robustness:** 4 life assumptions × 2 investment paces = 8 cases.
- **SQL techniques:**
  - CTE chains, window functions with `RANGE` frames, `QUALIFY`, `LAG`, self-joins, `UNPIVOT`.
  - `FILTER` aggregates, `ASOF JOIN`, `GROUPING SETS`, `generate_series`.

## How I checked it

- **7 automated checks** (`sql/99_checks/`) pass on every run:
  - No duplicate facts.
  - Quarters sum to the year.
  - One value per calendar quarter.
  - Signs.
  - No missing key concepts.
  - Price-return range.
  - Amazon segments equal the SEC total.
- **Reconciliation to the 10-Ks** ([`docs/reconciliation.md`](docs/reconciliation.md)):
  - Capex, operating cash flow and stock-based compensation for the latest fiscal year of all six companies: **20 of 20 figures match to the million**.
  - Plus 48 hand-typed Amazon segment figures.
- **Apple as control:** it is not in the AI capex race, and it ranks last in every case.

## Limitations

- **Impairments** are not projected.
- **Growth needed** assumes new revenue earns the average EBITDA margin.
- **Server share** (32–42 %) is Amazon's, applied to all four companies.
- **AWS share of the wall** is an allocation by its share of additions, not a reported figure.
- **Burry's original post** could not be read; his figure is cited from the press.
- **Backlog concentration** by customer is not disclosed.

## Reproduce (Windows PowerShell)

```
pip install -r requirements.txt
$env:SEC_USER_AGENT = "Your Name your@email"
py python\download_sec.py --start 2009q1 --end 2026q2
py python\run_all.py
py python\charts.py
py python\charts.py --lang en
```

`run_all.py` runs every query in order, runs the checks (PASS = 0 rows) and exports every `mart_*` table to `outputs/tables/`.

## Repository

| Path | What |
|---|---|
| `sql/` | 14 queries plus setup and checks, commented line by line (English) |
| `es/sql/`, `es/python/` | The same code with the original Spanish comments |
| `python/` | Download, run and charts only; all analysis is SQL |
| `data/ref/` | Hand-built reference tables with sources |
| `docs/` | Decision log, figures register, reconciliation, methodology, data dictionary |
| `outputs/charts/` | Charts in Spanish and English (`*_slides` = without titles, for the deck) |

*Author: Javier Rubio Echevarria, Mathematics and Data Science (UCM). Not investment advice.*

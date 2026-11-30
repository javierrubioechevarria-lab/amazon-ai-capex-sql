# Reconciliation against the filings

Checked on 29-11-2026. For each company, the latest fiscal year is compared against the cash flow statement of its 10-K on EDGAR.

- **Value in my table** is the sum of the 4 quarters built by the pipeline (Q04 quarterization + Q05 calendarization, read from `mart_cash`, TTM at the fiscal year-end quarter). It is not the annual figure read directly from the data.
- A match therefore also validates the quarterization: the 10-Q YTD subtraction, the Q4 derived from the 10-K, and the restated YTDs.

All figures are in millions of USD.

| Company | Fiscal year | Concept | Value in my table | Value in the 10-K | Match | Link to the filing |
| --- | --- | --- | --- | --- | --- | --- |
| AMZN | 2025 (Dec) | Capex (purchases of property and equipment) | 131,819 | 131,819 | Yes | [10-K 2025](https://www.sec.gov/Archives/edgar/data/1018724/000101872426000004/amzn-20251231.htm) |
| AMZN | 2025 (Dec) | Operating cash flow | 139,514 | 139,514 | Yes | same |
| AMZN | 2025 (Dec) | Stock-based compensation | 19,467 | 19,467 | Yes | same |
| AMZN | 2024 (Dec) | Capex / OCF / SBC | 82,999 / 115,877 / 22,011 | 82,999 / 115,877 / 22,011 | Yes | same (comparative column) |
| MSFT | FY2025 (Jun) | Capex (additions to property and equipment) | 64,551 | 64,551 | Yes | [10-K FY2025](https://www.sec.gov/Archives/edgar/data/789019/000095017025100235/msft-20250630.htm) |
| MSFT | FY2025 (Jun) | Operating cash flow | 136,162 | 136,162 | Yes | same |
| MSFT | FY2025 (Jun) | Stock-based compensation | 11,974 | 11,974 | Yes | same |
| MSFT | FY2024 (Jun) | Capex / OCF / SBC | 44,477 / 118,548 / 10,734 | 44,477 / 118,548 / 10,734 | Yes | same (comparative column) |
| GOOGL | 2025 (Dec) | Capex | 91,447 | 91,447 | Yes | [10-K 2025](https://www.sec.gov/Archives/edgar/data/1652044/000165204426000018/goog-20251231.htm) |
| GOOGL | 2025 (Dec) | Operating cash flow | 164,713 | 164,713 | Yes | same |
| GOOGL | 2025 (Dec) | Stock-based compensation | 24,953 | 24,953 | Yes | same |
| META | 2025 (Dec) | Capex | 69,691 | 69,691 | Yes | [10-K 2025](https://www.sec.gov/Archives/edgar/data/1326801/000162828026003942/meta-20251231.htm) |
| META | 2025 (Dec) | Operating cash flow | 115,800 | 115,800 | Yes | same |
| META | 2025 (Dec) | Share-based compensation | 20,427 | 20,427 | Yes | same |
| NVDA | FY2026 (Jan 2026) | Capex (property, equipment and intangibles) | 6,042 | 6,042 | Yes | [10-K FY2026](https://www.sec.gov/Archives/edgar/data/1045810/000104581026000021/nvda-20260125.htm) |
| NVDA | FY2026 (Jan 2026) | Operating cash flow | 102,718 | 102,718 | Yes | same |
| NVDA | FY2026 (Jan 2026) | Stock-based compensation | 6,386 | 6,386 | Yes | same |
| AAPL | FY2025 (Sep) | Capex | 12,715 | 12,715 | Yes | [10-K FY2025](https://www.sec.gov/Archives/edgar/data/320193/000032019325000079/aapl-20250927.htm) |
| AAPL | FY2025 (Sep) | Operating cash flow | 111,482 | 111,482 | Yes | same |
| AAPL | FY2025 (Sep) | Share-based compensation | 12,863 | 12,863 | Yes | same |

## Amazon segment note (ref_amzn_segments, typed by hand)

All values below are in millions of USD.

| Item | Years | Result | Source |
| --- | --- | --- | --- |
| PP&E additions by segment (NA, INTL, AWS, Corporate) | 2018–2025 | All 32 values match | 10-K 2020 (2018–2020), 10-K 2021 (2019–2021), 10-K 2024 (2022–2024), 10-K 2025 (2023–2025) |
| Finance-lease additions, AWS | 2018–2025 | 8,400 / 10,600 / 7,700 / 3,500 / 253 / 117 / 238 / 1,900: all match | Footnote (2) of the same tables |
| Finance-lease additions, NA + INTL | 2018–2025 | 2,000 / 3,800 / 5,600 / 3,600 / 422 / 525 / 616 / 1,000: all match | Footnote (1) |

The footnotes also report additions under build-to-suit leases (called "financing obligations" in the 10-K 2020). These are not in the project and are a declared limitation.

| Segment | 2018 | 2019 | 2020 | 2021 | 2022 | 2023 | 2024 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Retail (NA + INTL) | 3,000 | 1,300 | 2,700 | 5,600 | 3,200 | 356 | 89 |
| AWS | 245 | 0 | 130 | 51 | 20 | 1 | 8 |

For AWS they are negligible. For retail, the leased share of additions in 2021–2022 would be higher if they were included.

## Useful-life changes (ref_useful_life)

| Company | Change | Effect in the filing | Source |
| --- | --- | --- | --- |
| MSFT | Jul 2020: servers 3→4, network 2→4 years | FY2021 operating income +2.7 bn, net income +2.3 bn | 10-K FY2021, Note 1 |
| MSFT | Jul 2022: servers and network 4→6 years | FY2023 operating income +3.7 bn, net income +3.0 bn | 10-K FY2023, Note 1 |
| GOOGL | 2021: servers 3→4, certain network 3→5 years | 2021 depreciation −2.6 bn, net income +2.0 bn | Q4 2021 earnings release (10-K 2021 not read) |
| GOOGL | 2023: servers 4→6, certain network 5→6 years | 2023 depreciation −3.9 bn, net income +3.0 bn | 10-K 2023, Note 1 |
| META | Q2 2022: 4→4.5; Q4 2022: 4.5→5 years | 2022 depreciation −0.86 bn, net income +0.69 bn (both changes) | 10-K 2022, Note 1 |
| META | Jan 2025: most servers and network to 5.5 years | 2025 depreciation −2.92 bn, net income +2.59 bn | 10-K 2025, Note 1 |
| AMZN | Jan 2025: subset of servers and networking 6→5 years | 2025 depreciation +1.4 bn, net income −1.0 bn (the 10-K 2024 had anticipated +0.7 bn) | 10-K 2025, Note 1 |

Corrections made:
- GOOGL 2021 network equipment went 3→5 years, not 4→5.
- GOOGL 2021 depreciation effect was −2.6 bn; the old row said −2.0 bn, which is the net-income effect.
- Amazon 2025 now uses the actual +1.4 bn instead of the +0.7 bn forecast.

## Burry
The original post on X could not be read. The secondary sources agree on the following points:
- 176 bn of understated depreciation in 2026–2028.
- Five companies: Amazon, Microsoft, Alphabet, Meta and Oracle.
- Earnings overstated in 2028 by ~26.9 % at Oracle and ~20.8 % at Meta.

The "~20 % of combined earnings" that some outlets repeat is a misreading. It has been removed from the project.

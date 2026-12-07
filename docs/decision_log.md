# Decision log

Write each decision when you make it, not at the end. This is your cheat sheet for interviews.

| Date | Step | Decision | Alternative discarded | Why |
| --- | --- | --- | --- | --- |
| 2026-11-29 | Q01 | Keep only 10-K, 10-Q and their amendments (/A); drop 8-K and 11-K | Keep every filing in the data set | 11-K filings are the employee savings plan's accounts, not the company's; 8-K recasts restate history for segment changes, while the consolidated totals we use come from the 10-K/10-Q [Probable, to check in Q03] |
| 2026-11-29 | Q01 | Add Google Inc (CIK 1288776) as GOOGL before Oct 2015 | Start Alphabet's series in 2015q4 | Alphabet only got its own CIK in the Oct 2015 reorganization; without Google Inc, GOOGL would miss 2015 Q1-Q3 |
| 2026-11-29 | Q01 | Data runs to the June 2026 quarter (NVDA: July 2026) | Wait for the 2026q4 SEC file | The SEC publishes the Oct-Dec filings (Q3 2026 results) in early January; README states "data through Q2 2026" |
| 2026-11-29 | Q01 | When Google Inc and Alphabet both filed for the same period (10-Q Sep 2015, both filed 2015-10-29), keep Alphabet's | Keep both / keep the first one | Same report filed twice during the reorganization; the successor is the entity whose series continues |
| 2026-11-29 | Q02 | Map each concept to a ranked list of tags per company (data/ref/ref_tag_map.csv) | One tag per concept for everyone | Companies change tags over time (ASC 606 in 2018, NVIDIA used 3 capex tags); a ranked list keeps the series continuous |
| 2026-11-29 | Q02 | Amazon capex = gross purchases (PaymentsToAcquireProductiveAssets first) | Net of incentives | The newer gross definition is what Amazon reports today; the old net tag only fills 2012-2015 |
| 2026-11-29 | Q02 | Accept that "depreciation" is not identical across companies (MSFT includes intangibles and other; GOOGL only PP&E) | Hand-adjust each company | No consistent split in the main statements; declared as a limitation |
| 2026-11-29 | Q03 | Tie-break: tag priority, then latest filing, then Alphabet over Google Inc | Latest filing first | Priority first keeps one definition per concept; latest filing then captures restatements |
| 2026-11-29 | Q04 | Quarter = V(d,k) - V(d-3m,k-1) on durations, not LAG within fiscal year | LAG inside fiscal year | Works for any fiscal calendar, the Q4 and Amazon's trailing-12-month figures with one rule |
| 2026-11-29 | Q04 | Use restated quarters implied by later YTD figures | Keep the first published quarter | Microsoft restated Jul-Sep 2025 D&A (13.1bn -> 8.1bn); otherwise FY2026 quarters do not add up |
| 2026-11-29 | Q05 | Calendar quarter = quarter of (period end - 45 days) | Fiscal quarters | Makes MSFT, AAPL and NVDA comparable with calendar-year companies |
| 2026-11-29 | Q09 | Depreciation cohort model with construction delay D and useful life L, calibrated 2021+ by lowest MAPE | Life only, no delay | Data centers depreciate only once in service; adding D cut META's error from ~19% to ~7% in the prototype |
| 2026-11-29 | Q09 | Pre-2015 quarterly capex = annual / 4 | Start the model in 2015 | Lives up to 8 years need capex from 2012; even split is a declared assumption |
| 2026-11-29 | Q10 | Wall measured model vs model (year 2 minus last 4 quarters) | Model year 2 vs reported D&A | Model bias cancels out |
| 2026-11-29 | Q12 | 10-Q/10-K filing date used as earnings date; window [last close before, first close from next day] | Hand-collect earnings dates | Window covers release on the same day or the day before; descriptive only |
| 2026-11-29 | Q12 | Exposure ranking = sum of ranks of 3 alerts, robustness across 3 useful lives, Apple as control | Weighted z-scores | No invented weights; easy to explain and to audit |
| 2026-11-29 | checks | c02 checks fiscal years from 2018 | All years | Known pre-2018 gaps: MSFT FY2016 restated under ASC 606; Amazon capex definition change 2016-2017 |
| 2026-11-29 | Q12 | Main ranking case = common assumption for all (1 year build, 6-year life), "stop today" | Each company's own calibrated life | GOOGL ranked 1st only under its own calibration (worst fit, 24% error, delay at the grid limit). Comparison needs the same assumption for all; own calibrations stay as sensitivity |
| 2026-11-29 | Q12 | Report "most exposed" as count of 8 cases plus the channel of exposure | One winner from one case | No company is 1st in all 8 cases; the channel (cash, depreciation, return) is what the committee can act on |
| 2026-11-29 | Framing | Client = Amazon's board; the other three are peers | An investment committee; a generic "cloud platform" board | Consulting needs a concrete client with concrete levers. Chosen AFTER measuring all four (most exposed in 5 of 8 cases, most sensitive to useful life) and stated as such |
| 2026-11-29 | Scope | Separate AWS from retail using the 10-K segment note (hand-built table with sources) | Treat Amazon's capex as AI capex | Much of Amazon's capex is logistics, not AI |
| 2026-11-29 | Scope | Market angle (F) moved to an appendix; NVIDIA (E) one appendix slide | Keep both in the main story | F cannot prove anything without consensus expectations; E has one interesting result (NVIDIA leads) |
| 2026-11-29 | Data | Extend SEC history to 2009 | Cap useful life at 6 years | GOOGL and META hit the history limit of the model; more history beats a narrower grid |
| 2026-11-29 | Q09 | Calibrate Amazon against PP&E depreciation from the 10-K segment note (annual 2021-2025) | Cash-flow D&A line | Amazon's cash-flow line includes content and operating-lease amortization (65.8bn vs 41.9bn in 2025); it biased the implied life to 4 years |
| 2026-11-29 | Q13 | AWS share of the depreciation wall = AWS share of PP&E additions 2024-2025 | Model AWS separately | Only 8 annual points per segment; a proportional split is transparent and declared |
| 2026-11-29 | Q14 | Burry test as upper bound (life applied to all capex) plus a servers-only estimate (32% Amazon share) | Present the model figure as the answer | Buildings last 25-40 years; applying 4 vs 6 years to them overstates the effect |
| 2026-11-29 | Data | Amazon useful-life history taken from its 10-Ks (2020, 2022, 2024, 2025) | Press summaries | Verifiable primary source; corrects the "prudent Amazon" story: it extended three times before shortening in 2025 |
| 2026-11-29 | Q05/Q06 | Add stock-based compensation (ShareBasedCompensation; MSFT 2010-2017 also AllocatedShareBasedCompensationExpense) and report FCF and coverage ex-SBC | Ignore SBC | SBC is a real cost added back in operating cash flow; without it FCF looks better than the cash a buyer of the business would see |
| 2026-11-29 | Q06 | Keep capex_adj (capex + finance-lease principal) but label it a proxy of cash out, not of new capacity | Treat it as total investment | Principal repays leases signed years ago; new leased capacity is in Amazon's segment note (Q13-F) |
| 2026-11-29 | Q13 | Add AWS incremental return (new sales / additions lagged 1 and 2 years) | Only asset turnover | Turnover mixes old and new assets; the incremental ratio isolates what new money brings |
| 2026-11-29 | Q13 | Add revenue growth needed to absorb the wall (dep increase / 2025 EBITDA margin, 2 years) | Present the gross wall alone | The gross wall assumes revenue does not grow; the board needs to know the growth that neutralises it. Strong assumption declared: new sales earn the average EBITDA margin |
| 2026-11-29 | Q13 | Add Amazon finance-lease additions by segment (10-K footnote), AWS and retail | Ignore leased capacity | AWS leased share fell from ~85% (2018) to ~2% (2025): cash capex now captures almost all AWS investment, so cash-capex growth since 2021 overstates the growth in total investment |
| 2026-11-29 | Q13 | Label every figure by scope: Amazon total (model), AWS (10-K), AWS attributed (allocation) | Mixed tables | The advisor flagged scope mixing; an attributed figure is not a published one |
| 2026-11-29 | Q14 | Burry test as a range of server shares: 0.32 (Amazon stock 2025), 0.424 (Amazon 2025 gross flow), 1.0 (all capex) | One central 0.32 estimate | Stock understates the AI-heavy new investment; flow is closer to what 2026-2028 depreciation will be built from. Shares are Amazon's applied to all four: declared |
| 2026-11-29 | Data | MSFT PP&E net includes finance-lease right-of-use assets (FY2025 leases note: 44,015 musd) | Earlier note said it does not | Earlier claim was wrong; corrected in the tag map |
| 2026-11-30 | Data cut | Pipeline (SEC zip) ends Q2 2026; Q3 2026 (results of 29-10-2026) added by hand in data/ref/ref_amzn_latest.csv from Amazon's earnings release, with links | Wait for the 2026q4 SEC zip (January) | The Q3 10-Q enters the next quarterly zip; Q3 changes the thesis, so waiting is not an option. Hand figures are marked as such |
| 2026-11-30 | Thesis | Two-part answer: on profit, returns arrive faster than the depreciation wall; on cash, Amazon is ever more stretched (coverage ~128 % gross / 125 % net; FCF -42.4 bn; long-term debt 65.6 -> 173.1 bn in 9 months) | "Va justo" (AWS 0.6 pt headroom vs 2025 growth) | Q3 2026: AWS +39.3 %, TTM +32.4 %, backlog 578 bn; the old title was contradicted by the data, so it changes |
| 2026-11-30 | Capex scenario | Present a +25 % to +50 % range, no central case | Call +50 % the central 2027 case | "Meaningfully more" in 2027 has no figure; picking +50 % would be an inference shown as data |
| 2026-11-30 | Definitions | Cash coverage in the pipeline uses gross capex (purchases of P&E); Amazon's FCF uses capex net of proceeds and incentives. Both shown, labeled | Mix them | Otherwise -42.4 bn (Amazon) and the pipeline's figure never match |
| 2026-11-30 | Code language | Code comments in English in `sql/` and `python/`; the original Spanish comments kept in `es/` | Spanish only, or bilingual comments in one file | The repo is for international readers; the Spanish copy is for study. Code is identical (checked by stripping comments); only `sql/08` changes one label, " años" to " years" |
| 2026-12-07 | Reference tables | Remove `ref_earnings_dates.csv` and `ref_lease_commitments.csv` and their two load lines | Keep them empty | Both were templates from the first plan. No query ever read them: earnings dates come from the filing date (Q12) and Amazon commitments from `ref_amzn_commitments.csv` (Q13-H). Empty inputs suggest unfinished work |
| 2026-12-07 | Data labels | Two Spanish labels in Q13 output ("AWS atribuido" and a note) changed to English; `charts.py` updated to match | Leave them | The CSV tables are public in the repo; labels must match the code language. Needs one new run of `run_all.py` before `charts.py` |
| | | | | |

## Kill criteria (write them BEFORE looking at the data)

| Hypothesis | What would kill it | Threshold |
| --- | --- | --- |
| H1 Cash | | |
| H2 Depreciation | | |
| H3 Financing | | |
| H4 Return | | |
| H5 NVIDIA mirror | | |
| H6 Market | | |

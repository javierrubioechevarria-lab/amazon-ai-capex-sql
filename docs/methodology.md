# Methodology

*Spanish version: [methodology.es.md](methodology.es.md)*

This document explains how the analysis is built, step by step, and why each step exists. Each section names the SQL file that does the work. For the decisions and the alternatives that were rejected, see [decision_log.md](decision_log.md); for every figure and its source, see [figures_register.md](figures_register.md); for every table and column, see [data_dictionary.md](data_dictionary.md).

## 1. The question and the frame

**Client:** Amazon's board. **Question:** is Amazon investing in AI capacity too early?

The question is split into six testable hypotheses:

| Hypothesis | Question | Query |
|---|---|---|
| H1 Cash | Is capex paid for with the cash the business generates? | Q06 |
| H2 Depreciation | Is depreciation growing faster than revenue, which useful life explains it, and how much depreciation is coming in the next two years? | Q08, Q09, Q10 |
| H3 Funding | Where does the money come from? Is the investment crowding out shareholder returns or adding debt? | Q07 |
| H4 Return | Does the investment bring new revenue? | Q11 |
| H5 Mirror | Does NVIDIA's revenue follow the big four's capex? | Q11 |
| H6 Market | Does the stock react worse when capex runs ahead of revenue? (descriptive only) | Q12 |

**Companies.** Amazon is the client. Microsoft, Alphabet and Meta are the peers: with Amazon, the four largest AI capex spenders. NVIDIA is the main supplier (H5). Apple is the **control**: a large technology company that does not build AI data centers at the same scale. If the framework ranked Apple as exposed, the framework would be wrong.

## 2. Data

**Source.** SEC Financial Statement Data Sets, 2009Q1 to 2026Q2: every 10-K and 10-Q filed in XBRL, one zip per quarter, downloaded by `python/download_sec.py`. Four tables are used: `sub` (one row per filing), `num` (every number), `tag` (tag definitions) and `pre` (how each line is presented).

**Why this source.** It is free and official, covers every listed US company in the same format, and is what the companies themselves filed. The cost is that it is raw: the same figure appears many times, every company tags concepts differently, and many figures are year-to-date. Steps 3 to 5 deal with that.

**Hand-entered data** (in `data/ref/`, with a source link on every row), used only where the SEC data cannot answer:
- Amazon's segment note (AWS, North America, International), 2018-2025, from the 10-Ks.
- Amazon's Q3 2026, from the earnings release, because the SEC zip that contains it is published only in January (see section 10).
- Amazon's commitments not yet on the balance sheet, from Note 7 of the 2025 10-K.
- Each company's declared useful-life changes and their effect.
- The concept → tag map built from Q02.

**Prices** (H6 only): adjusted daily closes, downloaded by `python/download_prices.py`.

## 3. From filings to one clean figure (Q01-Q03)

**Q01 · Universe.** Which filings exist for each company, and whether there are gaps or duplicates. It found that Google Inc (CIK 1288776) filed the accounts until Alphabet was created in 2015, and that one 10-Q appears under both; Alphabet's is kept. 8-K and 11-K filings are excluded because they are not the company's accounts.

**Q02 · Tag discovery.** The same concept is tagged differently by company and by year (NVIDIA used three tags for capex). This query searches the text the reader sees on each line of the statements to find the candidate tags. The result became `ref_tag_map.csv`: concept → tag, with a priority and a reason.

**Q03 · Clean facts.** One figure per company, concept, period end date and duration. Rules:
- Only 10-K and 10-Q filings.
- Only USD and consolidated figures (no segment, no subsidiary).
- Duration consistent with the statement: balances for the balance sheet, flows for the income and cash flow statements.
- When several candidates remain: the preferred tag first, then the most recent filing (it includes restatements), then Alphabet over Google Inc.

Cost of taking the latest version: the analysis sees today's restated history, not what the market knew at the time.

## 4. Year-to-date figures to quarters (Q04)

Cash flow statements in 10-Qs are year-to-date, and the fourth quarter has no 10-Q at all. The key identity:

> quarter(d) = V(d, k quarters) − V(d − 3 months, k − 1 quarters)

Both figures start on the same day, so the difference is exactly the quarter ending on `d`. It works for any quarter and any fiscal calendar.

A second idea fixes restatements. A 10-Q that reports both the quarter and the year-to-date figure implies, by subtraction, the previous year-to-date figure **already restated**. Without it, Microsoft's four quarters of fiscal 2026 did not add up to its annual figure.

Check c02 confirms that the four computed quarters add up to the reported annual figure, within 1 %, from fiscal 2018.

## 5. Calendar quarters and a wide table (Q05)

Fiscal years differ: Microsoft closes in June, Apple in September and NVIDIA at the end of January. Every quarter is mapped to a calendar quarter with:

> calendar quarter = quarter of (fiscal period end − 45 days)

So each fiscal quarter goes to the calendar quarter that holds most of its months. The data is then pivoted to one row per company and quarter, with one column per concept, plus an integer quarter index (`q_idx`) so that window functions measure distance in calendar quarters rather than in rows.

## 6. Cash, funding and depreciation trends (Q06-Q08)

All flow metrics use the **trailing twelve months (TTM)**, the sum of the last four quarters, which removes seasonality. A TTM figure is produced only when all four quarters exist.

**Q06 · Cash coverage (H1).** The headline metric is **cash coverage = capex / operating cash flow**. Above 100 %, the company is investing more cash than its business generates. Variants:
- Adding finance-lease principal: a proxy for cash out, available only where reported.
- Removing stock-based compensation (SBC) from operating cash flow: coverage "as if employees were paid in cash".

Also computed: capex intensity, free cash flow, free cash flow after buybacks and dividends, and net cash.

**Capex definition.** The pipeline uses **gross capex** (purchases of property and equipment). Amazon's own free cash flow uses capex **net** of proceeds from sales and incentives. Both appear in the Amazon case, always labelled.

**Q07 · Sources and uses (H3).** For each calendar year, sources (operating cash flow, debt issued) against uses (capex, buybacks, dividends, debt repaid, lease principal). The **funding gap** is how much uses exceed operating cash flow.

**Q08 · Depreciation trends (H2a).** Depreciation / capex (below 1, the asset base is still growing, so depreciation will rise) and depreciation growth against revenue growth. Useful-life changes are marked in the quarter they took effect.

## 7. The cohort depreciation model (Q09)

This is the core of the project. Depreciation is rebuilt from capex. Each quarter's capex is a **cohort**, depreciated in equal parts over `L` quarters, starting after a construction lag of `D` quarters (a data center is not depreciated until it is in service).

> model depreciation(t) = [capex(t−D−L) + … + capex(t−D−1)] / L

**Calibration.** Every combination of `D` (0-12 quarters) and `L` (3-15 years, in half-year steps) is tried. The one with the lowest mean absolute percentage error against reported depreciation since 2021 is kept. That `L` is the **implied useful life**: a blend of land, buildings and servers, not the life of a server. Capex history starts in 2007; where no quarter exists, the annual figure divided by four is used.

**Amazon is calibrated differently.** Its cash flow depreciation line also includes video and music content and operating-lease amortization: 65.8 bn in 2025, against 41.9 bn of property and equipment depreciation. Calibrating against the large figure gave an implied life of 4 years, artificially short. So Amazon is calibrated annually, 2021-2025, against property and equipment depreciation from the segment note. Result: 8 years.

**Identifiability.** For each company, the query also stores how many combinations come within 1 point of the best error, and the range of lives they cover. A narrow range means the life is well identified; a wide one means the data cannot tell the lives apart.

| Company | Implied life | Lag (quarters) | Error | Near-best range |
|---|---|---|---|---|
| Amazon | 8.0 years | 0 | 14.1 % | 7.5-9.0 years |
| Microsoft | 6.0 years | 0 | 10.3 % | 5.0-6.0 years |
| Alphabet | 14.0 years | 0 | 14.3 % | 13.0-14.0 years |
| Meta | 9.5 years | 1 | 6.8 % | 6.5-10.5 years |
| NVIDIA | 3.0 years | 0 | 20.7 % | 3.0 years |
| Apple | 6.5 years | 10 | 5.5 % | 6.0-8.0 years |

Alphabet's 14 years and NVIDIA's high error are the reason the main comparison does not rely on each company's own calibration (section 9).

## 8. The depreciation wall (Q10)

With the cohort model, depreciation is projected 8 quarters ahead under two scenarios:
- **stop_today:** no more capex. It gives the depreciation already committed.
- **flat_run_rate:** capex stays at the average of the last four quarters.

Six life assumptions are run: the implied life, ±1 year, fixed 4 and 6 years, and a **common assumption** for all companies (1 year of construction, 6 years of life).

> **wall** = (depreciation in year 2 − depreciation in the last 12 months) / operating income of the last 12 months

The wall is gross: it assumes revenue stands still. Comparisons are always model against model, so the model's own bias cancels out.

**Life choice** (B7): depreciation of the last four quarters with a 4-year life minus with a 6-year life, as a share of operating income. It measures how much profit depends on an accounting choice.

## 9. Return, NVIDIA and the exposure ranking (Q11-Q12)

**Q11 · Return (H4).** Asset turnover (revenue / average net property and equipment) and **incremental return**: the year-on-year increase in TTM revenue divided by TTM capex 4, 8 or 12 quarters earlier. Three lags are shown because the result depends on which one is chosen.

**Q11 · Mirror (H5).** Correlation between the big four's combined capex and NVIDIA's revenue, at lags of −4 to +4 quarters, in levels and in growth rates. Two series that both rise correlate in levels anyway; the growth-rate correlation is the one that counts.

**Q12 · Market (H6).** The stock's return against the Nasdaq-100 (QQQ), from the close before the filing to the close of the next day, split by whether capex grew faster than revenue. Without analysts' expectations, it is a description, not a cause.

**Q12 · Ranking.** Three alerts: cash coverage (higher is worse), the wall (higher is worse) and incremental return at 8 quarters (lower is worse). Companies are ranked on each alert and the ranks are added, with no invented weights. The ranking is repeated in **8 cases**: 2 scenarios × 4 life assumptions. The main case uses the common assumption and the stop_today scenario.

**Result:** Amazon is the most exposed in all 8 cases, and Apple the least exposed in all 8, as a control should be.

## 10. The Amazon case (Q13)

Each figure carries its scope, and scopes are never mixed:
- **[Amazon total]:** consolidated figures and the model.
- **[AWS]:** figures from the 10-K segment note.
- **[AWS attributed]:** the total wall multiplied by AWS's share of 2024-2025 asset additions. It is an attribution, not a published figure.

| Block | Question |
|---|---|
| A | How much of the investment is AWS, and how does AWS compare with retail? |
| B | How much profit did each useful-life change move, according to Amazon itself? |
| C | **Levers:** six investment paces (stop, −50 %, −25 %, flat, +25 %, +50 %) under two lives. How much cash each frees, and how big the wall is |
| D | AWS incremental return: new AWS revenue per dollar of AWS additions 1 and 2 years earlier |
| E | **Growth needed:** the revenue growth that would stop the wall from reducing operating income |
| F | How much capacity comes in through finance leases rather than purchases |
| G | How the investment is paid for, 12 months to Q3 2026 |
| H | How much of future spending is already signed |

**Growth needed (E):**

> new revenue needed = depreciation increase / EBITDA margin (2025)
> growth needed per year = (1 + new revenue needed / revenue 2025)^(1/2) − 1

The growth needed is compared with actual growth over the 12 months to Q3 2026, the same window for both scopes: AWS +32.4 %, Amazon as a whole +15.4 % (hand-entered from the earnings release). AWS has 8-14 points of headroom; Amazon as a whole is on the edge at a flat pace and 2-3 points short at the current pace.

The strong assumption is that new revenue earns the same EBITDA margin as the average: 52 % for AWS, 17 % for Amazon as a whole. If AI revenue earns less, more growth is needed.

**Data cut-off.** The SEC pipeline ends at Q2 2026. Q3 2026 was published on 29 October 2026 and changes the cash picture, so it is entered by hand in `ref_amzn_latest.csv`, with its link. These figures (capex, cash, debt, and AWS and total net sales) are used only in blocks E, G and H and in the charts, and are marked as hand-entered.

**+25 % and +50 %.** +25 % is roughly Amazon's actual capex in the 12 months to Q3 2026. Amazon said 2027 capex would be "meaningfully more" without giving a figure, so +50 % is the top of a range, not a central case.

## 11. The Burry test (Q14)

In November 2025, Michael Burry argued that the large platforms overstate earnings by stretching server lives. Q14 asks: if these companies depreciated over 4 years instead of 6, how much extra depreciation would they have over the next 12 quarters, as a share of operating income?

The model applies the life to all capex, including land and buildings, so applying it to everything gives an **upper bound**. The result is given as a range by the share of capex that is servers. The shares come from Amazon's 2025 10-K, for lack of a comparable breakdown for the others:
- **0.32:** servers in the gross asset stock (lower bound).
- **0.424:** servers in the 2025 gross additions.
- **1.0:** all capex (extreme, not realistic).

The declared effects of each company's own life changes are listed alongside.

## 12. Checks and reconciliation

Seven checks run after every build. Each returns the rows that break a rule and must return 0 rows:

| Check | Rule |
|---|---|
| c01 | No duplicated figure after Q03 |
| c02 | The four quarters from Q04 add up to the annual figure (1 % tolerance) |
| c03 | One figure per company, concept and calendar quarter |
| c04 | No negative quarterly revenue, capex or depreciation since 2015 |
| c05 | No gaps in the key concepts, 2015Q1-2026Q2 |
| c06 | No daily price change above 40 % (splits adjusted) |
| c07 | Amazon's hand-entered segment sales add up to SEC revenue (0.5 % tolerance) |

Beyond the checks, 20 key figures (capex, operating cash flow and SBC for each company and year) were compared by hand with the 10-K filings: all 20 match ([reconciliation.md](reconciliation.md)).

## 13. Main limitations

- Microsoft's depreciation line includes intangible amortization (Activision since 2023); Alphabet's does not.
- Microsoft and Alphabet do not report finance-lease principal separately, so the lease-adjusted coverage exists only for Amazon, Meta and NVIDIA.
- The implied life blends land, buildings and servers.
- The wall is gross: it assumes revenue stands still. Section 10, block E, answers how much revenue must grow.
- The server shares in Q14 are Amazon's, applied to all four companies.
- Q3 2026 is hand-entered and outside the automated checks.
- The analysis uses today's restated figures, not what was known at each date.
- H6 is descriptive: without analysts' expectations there is no "surprise".

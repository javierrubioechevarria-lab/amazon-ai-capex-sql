# Checks

One .sql file per check. Each file is a single SELECT that returns the rows that break a rule.
A check passes when it returns 0 rows. `python python/run_all.py` runs them all.

- c01_no_duplicate_facts.sql: no duplicated figure after the Q03 cleaning.
- c02_quarters_sum_to_year.sql: the 4 quarters from Q04 add up to the reported annual figure (1 % tolerance).
- c03_one_value_per_calendar_quarter.sql: one figure per company, concept and calendar quarter (Q05).
- c04_signs.sql: quarterly revenue, capex and depreciation are not negative since 2015.
- c05_no_missing_key_concepts.sql: no gaps in the key concepts between 2015Q1 and 2026Q2.
- c06_price_returns_range.sql: no daily price change above 40 % (splits are adjusted).
- c07_amzn_segments_vs_sec.sql: Amazon's hand-entered segment sales match the SEC annual revenue (0.5 % tolerance).

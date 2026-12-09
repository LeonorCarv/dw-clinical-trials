# Analytical queries

Exploration, multidimensional analysis and validation queries of the clinical
trials data warehouse. They answer questions of interest to anyone who
follows clinical research, and show the analytical SQL techniques and
dimensional modelling concepts of the course.

## 1. Data and scope

- **Source:** AACT / ClinicalTrials.gov extract, snapshot of **22 November 2026**.
- **Trials:** **118,940 distinct trials**, started between **2012 and 2024**, in
  oncology, neurology, cardiovascular and infectious diseases.
- **Database:** local PostgreSQL, database `aact`.
- **Schemas:** `staging` (loaded extract), `clean` (cleaned data) and `dw`
  (dimensional model).
- **Fact tables:** `dw.fact_trial` (118,940 rows), `dw.fact_monthly_activity`
  (1,388,118 rows) and `dw.agg_trials_year` (3,405 rows).
- **Coverage:** a trial can belong to several therapeutic areas and run in
  several countries. The selection does **not** represent every trial in the
  world, nor every trial in Portugal.

Building the warehouse passes every check of the pipeline (**23 cleaning
checks, 25 dimension checks and 35 fact checks, all with `ok = t`**). Each
query file ends with its own check.

## 2. Index

| File | Question | Main sources | Techniques |
|---|---|---|---|
| [`01_scope_by_area.sql`](./01_scope_by_area.sql) | How many trials are there in each therapeutic area? | `staging.scope_trial_area` | `JOIN`, `GROUP BY`, `COUNT(DISTINCT)`; overlapping categories |
| [`02_scope_volumes.sql`](./02_scope_volumes.sql) | How much data was extracted and loaded? | `staging` tables | `COUNT`, `SUM`, `UNION ALL`; profile of the sources |
| [`03_trials_by_year_phase.sql`](./03_trials_by_year_phase.sql) | How did trial starts change by year and phase? | `dw.agg_trials_year`, year and phase | `ROLLUP`, `GROUPING`, `SUM` |
| [`04_phase_sponsor_analysis.sql`](./04_phase_sponsor_analysis.sql) | How are trials distributed by phase and lead sponsor sector? | `dw.agg_trials_year`, phase and sponsor type | `CUBE`, `GROUPING` |
| [`05_monthly_activity.sql`](./05_monthly_activity.sql) | How did monthly activity change in Portugal? | `dw.fact_monthly_activity`, month and country | Semi-additive measure, `LAG`, `AVG() OVER`, moving average |
| [`06_starts_completions.sql`](./06_starts_completions.sql) | How many trials started and finished each month in Portugal? | `dw.fact_monthly_activity`, month and country | Additive flow measures, `SUM() OVER`, running totals |
| [`07_top_sponsors.sql`](./07_top_sponsors.sql) | Which are the five largest sponsor groups in each sector? | `dw.fact_trial`, `dw.dim_sponsor` | `ROW_NUMBER`, `RANK`, `PARTITION BY` |
| [`08_geographic_distribution.sql`](./08_geographic_distribution.sql) | In which countries do most trials take place? | `dw.fact_trial`, country bridge, `dw.dim_country` | Bridge table, many-to-many, weights |
| [`09_results_reporting.sql`](./09_results_reporting.sql) | What share of completed trials has results posted? | `dw.agg_trials_year`, phase and sector | `GROUPING SETS`, `GROUPING`, ratio of sums |
| [`10_trial_duration.sql`](./10_trial_duration.sql) | How does the average duration vary by phase and sector? | `dw.agg_trials_year`, phase and sector | `GROUPING SETS`, average from sum and count |
| [`11_performance_comparison.sql`](./11_performance_comparison.sql) | Does the yearly aggregate speed up the same analysis? | `dw.fact_trial`, `dw.agg_trials_year` | `EXPLAIN (ANALYZE, BUFFERS)`, comparison of plans |
| [`12_drill_across.sql`](./12_drill_across.sql) | How do trial starts and first results postings in Portugal compare? | `dw.fact_monthly_activity`, `dw.fact_trial` | Drill-across, separate aggregation joined at month level |
| [`13_participants.sql`](./13_participants.sql) | How many participants do trials enrol, with and without the very large trials? | `dw.fact_trial`, `dw.dim_trial_status`, `dw.agg_trials_year` | `FILTER`, `ROLLUP`, `PERCENTILE_CONT` (non-additive median) |
| [`14_final_rule.sql`](./14_final_rule.sql) | Did results reporting change after the US Final Rule of 2017? | `dw.fact_trial`, role-playing primary completion date, country bridge | Role-playing dimension, `ROLLUP`, `PERCENTILE_CONT`, `EXISTS` through a bridge |

Files **01-02** are exploratory; **03-10**, **13** and **14** are the business
analyses; **11** is a technical performance test; **12** crosses measures of
two fact tables.

## 3. Results on the local build

The results below were obtained by running the scripts on a local PostgreSQL
with the extract above. The last query of each file, when there is one, is a
check and not a second business question.

### 01. Scope by therapeutic area

- Oncology **48,973** trials; neurology **36,809**; cardiovascular **26,957**;
  infectious diseases **20,241**.
- **118,940** distinct trials have at least one area (`coverage_ok = t`).
- There are **132,980 trial-area pairs**; **13,673 trials** belong to more
  than one area.
- **Reading:** the counts by area cannot be added up and called the number of
  distinct trials.

### 02. Volumes of the extract

- **118,940** trials; **205,285** sponsor rows; **241,497** interventions;
  **1,303,182** condition rows; **913,860** adverse event rows.
- **182,181** trial-country rows in `staging.site_counts`, for **973,705
  sites** (sum of `n_sites`).
- **21,593** trials have results; there are **48,266** rows in `result_groups`.
- **Reading:** counting rows of the sites table is not counting sites; one row
  can have `n_sites > 1`.

### 03. Trial starts by year and phase (2012-2024)

- Starts per year: **6,266 in 2012**, **11,832 in 2021** (highest of the
  period) and **11,622 in 2024**.
- 2024 is about **85.5% above** 2012, **within the selected scope**.
- `ROLLUP` gives the year and phase rows, the yearly totals and the grand
  total: **118,940** trials.
- The categories `Not applicable` and `Unknown` are kept, so that no trial is
  left out of the totals.

### 04. Phases and sponsor sectors

- **Academic and non-profit**: **87,227** trials (73.3%); **Industry**:
  **26,202** (22.0%); **Government**: **5,480** (4.6%); **Unknown**: **31**.
- In **Phase 1**, industry has **6,422** trials and academia **5,237**. In
  **Phase 2**, **5,488** and **14,146**.
- `CUBE` gives the results by phase and sector, the totals by phase, the
  totals by sector and the grand total (**118,940**).
- The sector is that of the **lead sponsor**, not of every sponsor of the
  trial.

### 05. Monthly activity in Portugal (2023-01 to 2026-10)

- **419** active trials in January 2023; highest value **429** in June 2024;
  **306** in October 2026.
- The count falls about **27.0%** between the first and the last month shown.
- `LAG` gives the change from the previous month; `AVG() OVER` gives the
  three-month moving average.
- **Check:** October 2026 in Portugal = **306** in the snapshot and **306** in
  schema `clean`.
- **Key limitation:** the scope has no trials started after 2024, so the later
  fall **does not show** a fall of all clinical activity in Portugal. The
  monthly statuses were rebuilt from the data in the snapshot, not observed
  month by month in the source.

### 06. Monthly starts and completions in Portugal (2022-2024)

| Year | Trials started | Confirmed completions |
|---|---:|---:|
| 2022 | 101 | 56 |
| 2023 | 87 | 67 |
| 2024 | 93 | 55 |
| **Total** | **281** | **178** |

- The difference of the flows in the period is **+103**; it does **not** mean
  that 103 of the trials started in the period are still active, because the
  completed trials may have started before 2022.
- `trials_completed` needs a confirmed completion (status `COMPLETED` and an
  `ACTUAL` final date); early terminations are not completions.
- `SUM() OVER` gives running totals from January 2022, not from the start of
  the data.
- **Checks:** starts **281 = 281** and completions **178 = 178**
  (`started_ok = t`, `completed_ok = t`).

### 07. Ranking of sponsor groups

| Sector | Group with most trials | Trials | Share of the sector |
|---|---|---:|---:|
| Academic and non-profit | M.D. Anderson Cancer Center | 1,132 | 1.3% |
| Government | National Cancer Institute (NCI) | 905 | 16.5% |
| Industry | GSK | 731 | 2.8% |

- The ranking is computed **separately for each sector** with `PARTITION BY`.
- `ROW_NUMBER` gives a unique position; `RANK` allows ties (visible, for
  example, in sector `Unknown`).
- The sum of trials over all groups matches `fact_trial`: **118,940** (`ok = t`).
- The analysis uses the **lead sponsor**, and `sponsor_group` to join the
  names of companies of the same group.

### 08. Geographic distribution

- Countries with most trials with sites: **United States (42,821)**, **China
  (14,870)**, **France (9,661)**, **Canada (7,786)** and **Spain (7,111)**.
- Weighted, the United States account for **38,630.2 equivalent trials**
  (**32.5%** of the weighted total).
- **Checks:** **189,939** trial-country pairs in `dw` and in `clean`; sum of
  the weights = **118,940** (`weights_ok = t`, `pairs_ok = t`).
- `trials_with_sites` counts a trial in each country where it has sites; the
  weighted share splits each trial among its countries by share of sites.
  Weighted values are **equivalent units**, not counts of distinct trials.

### 09. Results posted for completed trials (starts 2012-2021)

- **48,828** completed trials; **14,715** with results posted on
  ClinicalTrials.gov; overall rate **30.1%**.
- Rates by sector: **Industry 49.9%**, **Government 39.2%**, **Academic and
  non-profit 22.4%**.
- In Phase 3, for example: **75.8%** for industry and **23.2%** for academia.
- `GROUPING SETS` gives the detail by phase and sector, the subtotals and the
  grand total; each rate is **sum of completed trials with results / sum of
  completed trials**, never a simple average of the rates of the groups.
- **Checks:** **48,828 = 48,828** and **14,715 = 14,715**
  (`completed_ok = t`, `results_ok = t`).
- **Limitation:** posting on ClinicalTrials.gov is not the same as publishing
  a paper, and it does not by itself show a breach of reporting duties.

### 10. Average duration (starts 2012-2021)

- **85,081** trials in the period; **57,369** with a known duration (**67.4%**).
- Sum of the known durations: **1,978,487.8 months**; overall average:
  **34.5 months**.
- Average by sector: **Government 38.0 months**, **Academic and non-profit
  35.3**, **Industry 31.9**.
- The duration is approximate (days / 30.4375) and is computed only when the
  start and final completion dates are actual. It is **not limited to trials
  with status `COMPLETED`**.
- The overall average is `SUM(sum_duration_months) / SUM(n_with_duration)`,
  **not** the simple average of the averages of the groups.
- **Checks:** count **57,369 = 57,369**; sum **1,978,487.8 = 1,978,487.8**
  (`count_ok = t`, `sum_ok = t`). The average should not be extended to trials
  without actual dates.

### 11. Performance: detail versus aggregate

The same analysis (trials started by year and phase, 2012-2024) was run on
two fact tables with different grains, with `EXPLAIN (ANALYZE, BUFFERS)`.

| Indicator | `dw.fact_trial` | `dw.agg_trials_year` |
|---|---:|---:|
| Rows of the table read in the plan | 118,940 | 3,405 |
| Execution time of the recorded run | **264.2 ms** | **27.9 ms** |
| Shared buffers hit in the top node | 1,994 | 198 |

- Iver seven runs (median), the aggregate was about **9.5 times faster**.
- Both gave the same **114 groups**, totalling **118,940 trials**, with no
  differences (`different_groups = 0`, `same_results = t`).
- **Note:** this is **one run**, not a statistical benchmark. Times depend on
  cache, hardware, load and the execution plan. Run the file several times,
  write down both `Execution Time` values and compare the **median** of each
  alternative before reporting a typical speed-up. Do not change the data
  between runs.

### 12. Drill-across: trials started and first results in Portugal (2022-2024)

| Year | Trials started | Trials with first results posted in the year |
|---|---:|---:|
| 2022 | 101 | 38 |
| 2023 | 87 | 43 |
| 2024 | 93 | 53 |
| **Total** | **281** | **134** |

- Starts come from `dw.fact_monthly_activity`. First results come from
  `dw.fact_trial`, through the date dimension and the country bridge.
- **Drill-across:** each fact table is aggregated **separately at the same
  month level**, and only then are the series joined. The two fact tables,
  with different grains, are never joined directly.
- **Checks:** starts **281 = 281** and first results **134 = 134**
  (`started_ok = t`, `results_ok = t`).
- Country means **sites of the trial**, not the place where results were
  posted. The trials that started in a month are not the ones that posted
  results in that month: **134 / 281 is not a reporting rate**.

### 13. Participants, with and without the very large trials

| Phase stage | Trials with actual participants | Participants | Without very large trials | Average (all) | Average (without very large) | Median |
|---|---:|---:|---:|---:|---:|---:|
| Phase 1 | 10,849 | 460,567 | 460,567 | 42.5 | 42.5 | 23 |
| Phase 2 | 17,819 | 1,509,389 | 1,509,389 | 84.7 | 84.7 | 37 |
| Phase 3 | 8,204 | 7,734,241 | 5,901,784 | 942.7 | 719.9 | 196.5 |
| Phase 4 | 4,919 | 4,275,867 | 2,518,500 | 869.3 | 512.7 | 70 |
| Not applicable | 38,507 | 48,488,053 | 16,483,897 | 1,259.2 | 428.8 | 51 |
| **All phases** | **80,325** | **62,471,692** | **26,877,712** | **777.7** | **334.9** | **48** |

- **81** of the trials with actual participants have more than 100,000 of
  them. They hold **57.0%** of all actual participants; in the non-drug trials
  (`Not applicable`) they hold **66.0%**.
- Without them, the average falls from **777.7** to **334.9** participants
  per trial. The median (**48**) barely depends on them, and is the better
  summary of a typical trial.
- By start year (second query, from the aggregate), the share of participants
  in very large trials goes from **23.0%** (2013) to **78.3%** (2022 and 2024).
  The peaks of 2021 and 2022 (about 11 million participants each) come from a
  few mass trials; without them, both years have about 2.5 to 3.0 million.
- The median needs the detailed fact table: it is not additive, so it cannot
  be computed from the yearly aggregate.
- **Check:** totals with and without the very large trials are the same in
  `fact_trial` and `agg_trials_year` (**62,471,692** and **26,877,712**;
  `total_ok = t`, `without_large_ok = t`).

### 14. Results reporting before and after the US Final Rule

Completed trials (no phase 1) with an actual primary completion date in two
windows of four years: before (18 Jan 2013 to 17 Jan 2017) and after
(18 Jan 2017 to 17 Jan 2021) the rule.

| Period | Sector | Completed trials | % with results | % within 12 months | Median months to results |
|---|---|---:|---:|---:|---:|
| Before | Academic and non-profit | 6,488 | 20.7 | 5.8 | 17.5 |
| Before | Government | 415 | 35.4 | 12.0 | 14.4 |
| Before | Industry | 2,660 | 60.7 | 25.9 | 14.7 |
| Before | **All sectors** | **9,563** | **32.5** | **11.7** | **16.1** |
| After | Academic and non-profit | 12,918 | 21.3 | 8.5 | 13.8 |
| After | Government | 818 | 41.9 | 17.4 | 12.6 |
| After | Industry | 3,391 | 63.7 | 30.2 | 12.6 |
| After | **All sectors** | **17,127** | **30.7** | **13.2** | **13.2** |

- Within every sector, the share with results and the share posted within 12
  months went up, and the median time to post results went down (16.1 to
  13.2 months overall).
- The overall share with results still **went down** (32.5% to 30.7%) because
  the mix changed: academic trials, which report less, went from 68% to 75%
  of the completed trials. Comparing totals without looking at the sectors
  would point the wrong way (Simpson's paradox).
- For trials with sites in the **United States** (second query), the share
  with results changed little (**62.4%** to **64.0%**), but the share posted
  within 12 months went from **20.2%** to **27.7%**, and the median time from
  **16.5** to **13.1** months.
- The period comes from the **primary completion date**, a role-playing view
  of the date dimension (`dim_primary_completion_date`), with its attribute
  `final_rule_period`.
- **Check:** **26,690** trials in the two windows in `dw` and in `clean`
  (`ok = t`).
- **Limitation:** the project keeps only trials started from 2012 on, so the
  'before' window holds shorter trials. The comparison is descriptive and
  does not prove an effect of the rule.

## 4. How to run

After building the warehouse as in the main `README.md`, run the scripts from
the **repository root**. In Windows PowerShell, with `$psql` set to the path
of `psql.exe` (see the main README):

```powershell
& $psql -U postgres -d aact -v ON_ERROR_STOP=1 -P pager=off -f sql\04_queries\03_trials_by_year_phase.sql
```

Change the file name to run the other queries (`01` to `14`).
`ON_ERROR_STOP=1` stops at the first SQL error. Each file has comments and,
when useful, a final check query. The expected values refer to the extract
used in the project.

### Repeating the performance comparison

Run `11_performance_comparison.sql` several times on the same machine and
under the same conditions, and keep the `Execution Time` of **A (detail)**
and **B (aggregate)** each time. Report the median of each series, not the
best run. The final check must still show `same_results = t`.

## 5. Reading the results

1. **Scope and time.** Every value refers to the four selected areas and to
   trials started between 2012 and 2024. Values for 2025-2026 follow this
   group of trials; they do not include trials started in those years.
2. **Rebuilt snapshots.** Monthly activity was inferred from the dates, the
   statuses and the cleaning rules of the November 2026 extract. It is not a
   series of historical snapshots of the source.
3. **Additivity.** Monthly starts and completions are flows and can be summed
   over time. Active trials are **semi-additive**: do not sum them over months
   to get distinct trials, nor over countries to get a world total.
4. **Many-to-many relationships.** Areas and countries can repeat a trial.
   Bridge tables and weights must be used as the question requires.
5. **OLAP totals.** Detail rows, subtotals and the grand total from `ROLLUP`,
   `CUBE` and `GROUPING SETS` are different levels of the same result and
   **must not be added to each other**.
6. **Rates and averages.** Compute rates as numerator / denominator and
   averages as sum / count of the valid rows; never average percentages or
   averages of groups of different sizes.
7. **Participants.** Sums and averages of participants depend heavily on a
   few very large trials; show them with and without
   `dim_trial_status.is_large_enrollment`, or use the median.
8. **Results and durations.** Results reporting refers to results posted on
   ClinicalTrials.gov. Durations depend on known actual dates; missing dates
   and differences between groups limit the comparison.
9. **Descriptive reading.** Differences by phase, sponsor, country or year do
   not prove causality, clinical efficacy or a legal breach.

## 6. Use in the report and the visualization

To document each query in the report, follow the same order: **business
question, use, facts and dimensions, technique, main results, check,
limitations**. There is no need to copy the full tables of 45 or 128 rows: a
few relevant results and an explanation of the subtotals are enough.

The dashboards can show trends, comparisons by phase and sponsor, monthly
activity and geographic distribution, but must keep the definitions of the
indicators and the period and population filters visible. Running these
queries and checks does **not** replace checking the measures built in the
visualization tool against them.
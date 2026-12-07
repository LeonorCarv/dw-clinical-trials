# Staging and cleaning

| File | What it does | When to run it |
|---|---|---|
| `01_define_scope.sql` | Selects the trials in scope | Only to rebuild the extract (full AACT) |
| `02_extract_subset.sql` | Copies the columns needed to schema `staging` | Only to rebuild the extract (full AACT) |
| `03_staging_ddl.sql` | Creates the empty `staging` tables | Before loading the extract |
| `04_clean.sql` | Cleans `staging` into a new schema, `clean` | After loading the extract |
| `05_check_clean.sql` | Checks the result of the cleaning | After `04_clean.sql` |

The dimensions and facts are built from schema `clean` only. The `staging`
tables are never changed, and every value changed by a correction rule is
logged in `clean.dq_issue` (trial, table, column, rule, old value, new value).

## Tables in schema `clean`

| Table | Rows | Content |
|---|---:|---|
| `trial` | 118,940 | One row per trial: status, phase, lead sponsor, participants, sites, dates, durations |
| `sponsor` | 18,420 | Lead sponsors: name, agency class, parent group |
| `eligibility` | 118,940 | Sex, minimum and maximum age in years, healthy volunteers, age groups |
| `design` | 118,940 | Allocation, intervention model, purpose, masking |
| `trial_intervention_type` | 142,361 | Intervention types of each trial (drug, device, ...) |
| `trial_country` | 189,939 | Countries of each trial, number of sites and site share (weight) |
| `trial_condition` | 219,980 | MeSH condition terms of each trial |
| `mesh_term_category` | 3,931 | MeSH category of each condition term |
| `trial_area` | 132,980 | Therapeutic areas of each trial |
| `dq_issue` | 32,301 | Log of the values changed by the cleaning |
| `etl_run`, `manual_fix`, `country_name_map`, `sponsor_group_rule`, `mesh_category_fix` | | Control and reference tables used by the rules |

## Cleaning rules

Counts refer to the extract of the AACT snapshot of 2026-11-22.

### Trials (`clean.trial`)

| Problem found | Rule | Values changed |
|---|---|---:|
| Impossible enrollment: 20,121,212 participants in a single-site surgical trial (looks like the date 2012-12-12) and 1,000,000 anticipated in a single-site phase 2 trial | Set to NULL (`clean.manual_fix`, after reviewing every trial above 1,000,000) | 2 |
| Very large enrollment (above 100,000): real mass vaccination, mass drug administration and behavioural nudge studies | Kept, marked with `is_large_enrollment` (check results with and without them); carried to the warehouse as `enrollment_size` in `dim_trial_status` | 0 (105 marked) |
| Enrollment without a type (actual / estimated) | `ACTUAL` if completed or terminated, otherwise `ESTIMATED` | 4 |
| One enrollment column mixes real counts and estimates | Split into `participants_actual` and `participants_anticipated` | derived |
| Phase `NA` (not a drug trial) or missing | `NOT_APPLICABLE` (58,128) and `UNKNOWN` (27) | standardised |
| Placeholder end dates (2099, 2100) | Set to NULL | 5 + 5 |
| End date before the start date (withdrawn trials: they never started) | Set to NULL | 27 + 24 |
| Primary completion after the final completion | Set equal to the completion date | 132 |
| Date without a type (older records) | `ACTUAL`; `ESTIMATED` for withdrawn and not-yet-recruiting trials (start), for dates after the snapshot, and for trials with status Unknown when the date is in a month after the last update of the record (nobody confirmed it; e.g. NCT00904254, last updated in February 2012, start January 2015) | 19,883 + 2 + 7 |
| Estimated completion far in the future (2031 to 2071) | Kept: long follow-up is plausible, and the monthly snapshot stops at the snapshot date | 0 (1,585 trials) |
| No duration or time to results in the source | `duration_months` (start to completion, both actual, withdrawn excluded) and `months_to_results` (primary completion to results submission, NULL if results came first) | derived |

### Eligibility (`clean.eligibility`)

| Problem found | Rule | Values changed |
|---|---|---:|
| Ages stored as text in six units (`18 Years`, `6 Months`, `28 Days`, `12 Hours`, ...) | Converted to years (`min_age_years`, `max_age_years`) | converted |
| Maximum age of 120 years or more (e.g. `200 Years`), meaning "no limit" | Set to NULL, like an empty value | 476 |
| Sex missing | `UNKNOWN` | 32 |

### Design (`clean.design`)

| Problem found | Rule | Values changed |
|---|---|---:|
| 11 trials without a design row | Added with every attribute `UNKNOWN` | 11 |
| Allocation `NA` (single-arm trial) or missing | `NOT_APPLICABLE` (36,531) and `UNKNOWN` (162) | standardised |
| Intervention model, purpose or masking missing | `UNKNOWN` | standardised |
| Masked flags empty when there is no masking | `FALSE`; new column `is_blinded` | standardised |

### Sponsors (`clean.sponsor`)

| Problem found | Rule | Values changed |
|---|---|---:|
| Four names appear with two agency classes | Kept as separate sponsors (key = name + agency class) | 0 |
| The same company under many names (subsidiaries, countries, legal suffixes; e.g. 24 names for Johnson & Johnson) | `sponsor_group` from 37 rules in `clean.sponsor_group_rule`, applied to industry sponsors only (so that "University of Rochester" is not Roche) | 175 names |
| Agency class `UNKNOWN` (31 lead sponsors) | Kept as `UNKNOWN` | 0 |

Only lead sponsors are kept, as in the model (one per trial).

### Countries (`clean.trial_country`)

| Problem found | Rule | Values changed |
|---|---|---:|
| Outdated or unusual names: `Turkey (Türkiye)`, `Côte d’Ivoire`, `Burma`, `Serbia and Montenegro` | Renamed (`clean.country_name_map`) | 3,964 rows |
| One row without a country | `Unknown` | 1 |
| 7,758 trials without any site | One `Unknown` row with weight 1, so no trial is lost in joins | 7,758 |
| A trial runs in several countries | `site_share` = share of the trial's sites in each country (sums to 1 per trial), used as the bridge weight | derived |

### Conditions (`clean.trial_condition`, `clean.mesh_term_category`)

| Problem found | Rule | Values changed |
|---|---|---:|
| Each trial has its own terms (`mesh-list`) and all their ancestors (`mesh-ancestor`) | Only `mesh-list` terms are kept; ancestors were only needed for the scope | 1,083,202 rows dropped |
| A MeSH term can sit in several branches of the tree | One category per term: the first disease branch (`C..`, `F03`) in alphabetical order | rule |
| 565 terms missing from the MeSH tree extract (newer terms, e.g. COVID-19) | The 12 most frequent mapped by hand (`clean.mesh_category_fix`); the rest `UNCLASSIFIED` (3,802 of 219,980 rows) | 12 terms |

### Intervention types (`clean.trial_intervention_type`)

| Problem found | Rule | Values changed |
|---|---|---:|
| A trial lists several interventions of the same type | Kept once per trial and type | 241,497 rows to 142,361 |

## Checks (`05_check_clean.sql`)

23 automatic checks, all passing on the 2026-11-22 extract:

- no trial lost: every trial has one row in `trial`, `eligibility` and `design`,
  and at least one sponsor, country, condition, area and intervention type;
- the total number of sites (973,705) is the same as in `staging`, and the site
  shares of each trial sum to 1;
- no end date before the start, no primary completion after the completion, no
  placeholder dates, no date without a type, no actual date after the snapshot,
  no imputed actual date after the last update of a trial with status Unknown;
- enrollment = participants actual + participants anticipated;
- no missing phase, allocation or masking codes; every age converted.
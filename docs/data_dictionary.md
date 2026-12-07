# Data dictionary

Dimensions and fact tables of schema `dw`, as built from the AACT snapshot of
22 November 2026. The examples are real values from the warehouse. See
`docs/bus_matrix.md` for which fact table uses which dimension.

**General rules**

- Every dimension has an integer **surrogate key**; codes from the source are
  kept as attributes (e.g. `phase_code`, `agency_class`).
- No fact table has a NULL foreign key: missing dates point to row `0` of
  `dim_date` ("No date"), and missing descriptive values are `Unknown` or
  `Missing` members of their dimension.
- **History.** The warehouse is rebuilt in full from each AACT snapshot
  (`sql/run_all.sql`), so every dimension keeps only the current value of its
  attributes (type 1). The change of a trial over time is kept in the facts,
  not in the dimensions: in the milestone dates of `fact_trial` and in the
  monthly snapshot.
- **Junk dimensions** (trial status, design, population, intervention
  profile) keep only the combinations of values that occur in the data.

---

## 1. Dimensions

### `dim_date`: Date (conformed)

One row per day from 2005-01-01 to 2071-12-31 (all the trial dates), plus row
`0` = "No date". 24,472 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `date_key` | integer | Surrogate key in the form yyyymmdd; `0` = no date | `20240315`, `0` |
| `full_date` | date | Calendar date (NULL in row 0) | `2024-03-15` |
| `day_of_month` | smallint | Day of the month | `15` |
| `day_of_week` | smallint | ISO day of the week, 1 = Monday to 7 = Sunday | `5` |
| `day_name` | text | Name of the day | `Friday` |
| `is_weekend` | boolean | Saturday or Sunday | `false` |
| `month_number` | smallint | Month, 1 to 12 | `3` |
| `month_name` | text | Name of the month | `March` |
| `year_month` | text | Year and month | `2024-03` |
| `quarter` | smallint | Quarter, 1 to 4 | `1` |
| `year_quarter` | text | Year and quarter | `2024-Q1` |
| `semester` | smallint | Semester, 1 or 2 | `1` |
| `year` | smallint | Year | `2024` |
| `is_month_end` | boolean | Last day of the month | `false` |
| `is_year_end` | boolean | 31 December | `false` |
| `final_rule_period` | text | Before or after the US Final Rule (42 CFR Part 11, in force on 18 Jan 2017) | `Before Final Rule`, `After Final Rule`, `No date` |

**Views on `dim_date`**

| View | Kind | Used by | Content |
|---|---|---|---|
| `dim_registration_date`, `dim_start_date`, `dim_primary_completion_date`, `dim_completion_date`, `dim_results_posted_date` | Role-playing | `fact_trial` | All the columns of `dim_date`, renamed with the role as prefix (e.g. `start_year`, `primary_completion_final_rule_period`) |
| `dim_month` | Shrunken rollup | `fact_monthly_activity` | Last day of each month (`month_key`), with the month, quarter, semester, year and `final_rule_period` attributes |
| `dim_year` | Shrunken rollup | `agg_trials_year` | 31 December of each year (`year_key`) and `year` |

### `dim_therapeutic_area`: Therapeutic area group (conformed)

One row per combination of the four areas that occurs in the data. 15 rows (11
with more than one area).

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `area_group_key` | smallint | Surrogate key | `1` |
| `area_group_name` | text | Areas of the trial, in alphabetical order | `Oncology`, `Cardiovascular + Neurology` |
| `n_areas` | smallint | Number of areas, 1 to 4 | `2` |
| `is_multi_area` | boolean | More than one area | `true` |
| `has_cardiovascular` | boolean | Includes cardiovascular diseases | `true` |
| `has_infectious` | boolean | Includes infectious diseases | `false` |
| `has_neurology` | boolean | Includes neurology | `true` |
| `has_oncology` | boolean | Includes oncology | `false` |

### `dim_area` and `bridge_area_group`: Single therapeutic area

`dim_area` has one row per area (4 rows). `bridge_area_group` links each area
group to its areas (32 rows), so that trials can be counted by single area.

| Table | Attribute | Type | Description | Examples |
|---|---|---|---|---|
| `dim_area` | `area_key` | smallint | Surrogate key | `4` |
| `dim_area` | `area_name` | text | Area | `Oncology`, `Neurology` |
| `dim_area` | `mesh_term` | text | MeSH term whose descendants define the area in the scope | `Neoplasms`, `Nervous System Diseases` |
| `bridge_area_group` | `area_group_key` | smallint | Area group (FK to `dim_therapeutic_area`) | `11` |
| `bridge_area_group` | `area_key` | smallint | Area (FK to `dim_area`) | `4` |
| `bridge_area_group` | `weight` | numeric | 1 / number of areas of the group; sums to 1 per group | `1`, `0.5`, `0.333`, `0.25` |

### `dim_phase`: Phase (conformed)

One row per phase in the source. 9 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `phase_key` | smallint | Surrogate key | `6` |
| `phase_code` | text | Code in AACT | `PHASE3`, `PHASE1/PHASE2`, `NOT_APPLICABLE` |
| `phase` | text | Readable phase | `Phase 3`, `Phase 1/2`, `Not applicable` |
| `phase_stage` | text | Phase used for analysis: early phase 1 counted as phase 1, phase 1/2 as phase 2, phase 2/3 as phase 3 | `Phase 1`, `Phase 2`, `Phase 3`, `Phase 4`, `Not applicable`, `Unknown` |
| `phase_order` | smallint | Order for sorting, 1 to 9 | `6` |
| `is_drug_phase` | boolean | A drug development phase (false for `Not applicable` and `Unknown`) | `true` |

### `dim_sponsor_type`: Sponsor type (conformed, shrunken rollup of `dim_sponsor`)

One row per agency class. 8 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `sponsor_type_key` | smallint | Surrogate key | `1` |
| `agency_class` | text | Agency class in AACT | `INDUSTRY`, `NIH`, `FED`, `OTHER_GOV`, `OTHER`, `NETWORK`, `INDIV`, `UNKNOWN` |
| `sponsor_type` | text | Readable type | `Industry`, `US National Institutes of Health`, `Academic and other`, `Research network` |
| `sector` | text | Sector | `Industry`, `Government`, `Academic and non-profit`, `Unknown` |

### `dim_sponsor`: Lead sponsor

One row per lead sponsor (name + agency class). 18,420 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `sponsor_key` | integer | Surrogate key | `1` |
| `sponsor_name` | text | Name of the lead sponsor in AACT | `Janssen Research & Development, LLC` |
| `sponsor_group` | text | Parent group: companies of the same group under one name (37 rules, industry only); otherwise the sponsor's own name | `Johnson & Johnson`, `GSK`, `M.D. Anderson Cancer Center` |
| `agency_class` | text | Agency class in AACT | `INDUSTRY` |
| `sponsor_type` | text | Readable type | `Industry` |
| `sector` | text | Sector | `Industry` |
| `sponsor_type_key` | smallint | Sponsor type (FK to `dim_sponsor_type`) | `1` |

### `dim_country` and `bridge_country_group`: Country (conformed)

`dim_country` has one row per country where trials have sites, plus `Unknown`
(194 rows). Region and income group come from the World Bank country
classification. `bridge_country_group` links each group of countries used by
`fact_trial` to its countries (80,001 rows, 10,673 groups).

| Table | Attribute | Type | Description | Examples |
|---|---|---|---|---|
| `dim_country` | `country_key` | smallint | Surrogate key | `141` |
| `dim_country` | `country_name` | text | Country | `Portugal`, `United States`, `Unknown` |
| `dim_country` | `iso3_code` | char(3) | ISO 3166-1 alpha-3 code (NULL for `Unknown`) | `PRT`, `USA` |
| `dim_country` | `region` | text | World Bank region | `Europe & Central Asia`, `North America`, `Sub-Saharan Africa` |
| `dim_country` | `income_group` | text | World Bank income group | `High income`, `Upper middle income`, `Low income`, `Not classified` |
| `bridge_country_group` | `country_group_key` | integer | Group of countries (FK from `fact_trial`) | `1` |
| `bridge_country_group` | `country_key` | smallint | Country (FK to `dim_country`) | `141` |
| `bridge_country_group` | `weight` | numeric | Share of the trial's sites in the country; sums to 1 per group | `0.75` |

### `dim_condition` and `bridge_condition_group`: Condition

`dim_condition` has one row per MeSH condition term (3,931 rows).
`bridge_condition_group` links each group of conditions used by `fact_trial`
to its terms (100,488 rows, 29,464 groups).

| Table | Attribute | Type | Description | Examples |
|---|---|---|---|---|
| `dim_condition` | `condition_key` | integer | Surrogate key | `1` |
| `dim_condition` | `mesh_term` | text | MeSH term of the condition | `Breast Neoplasms`, `Alzheimer Disease` |
| `dim_condition` | `mesh_tree_number` | text | MeSH tree number (NULL for terms missing from the tree extract) | `C04.588.180` |
| `dim_condition` | `mesh_category_code` | text | Code of the MeSH disease category | `C04`, `C10`, `UNCLASSIFIED` |
| `dim_condition` | `mesh_category` | text | MeSH disease category | `Neoplasms`, `Nervous System Diseases`, `Unclassified` |
| `bridge_condition_group` | `condition_group_key` | integer | Group of conditions (FK from `fact_trial`) | `1` |
| `bridge_condition_group` | `condition_key` | integer | Condition (FK to `dim_condition`) | `1` |
| `bridge_condition_group` | `weight` | numeric | 1 / number of conditions of the group; sums to 1 per group | `0.5` |

### `dim_trial_status`: Trial status (junk)

One row per combination of status, enrollment type, enrollment size and date
types. 89 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `status_key` | smallint | Surrogate key | `1` |
| `status_code` | text | Overall status in AACT | `COMPLETED`, `RECRUITING`, `TERMINATED`, `UNKNOWN` |
| `overall_status` | text | Readable status | `Completed`, `Active, not recruiting` |
| `status_group` | text | Group of statuses | `Ongoing`, `Completed`, `Stopped or suspended`, `Unknown (not verified for 2 years)` |
| `enrollment_type_code` | text | Enrollment type in AACT | `ACTUAL`, `ESTIMATED`, `UNKNOWN` |
| `enrollment_type` | text | Whether the number of participants is actual or estimated | `Actual`, `Estimated`, `Unknown` |
| `enrollment_size` | text | Size of the enrollment | `Up to 100,000`, `Over 100,000`, `Missing` |
| `is_large_enrollment` | boolean | More than 100,000 participants (105 trials) | `false`, `true` |
| `start_date_type` | text | Whether the start date is actual or estimated | `Actual`, `Estimated` |
| `primary_completion_date_type` | text | Same, for the primary completion date | `Actual`, `Estimated`, `Missing` |
| `completion_date_type` | text | Same, for the final completion date | `Actual`, `Estimated`, `Missing` |

### `dim_design`: Study design (junk)

One row per combination of design attributes. 529 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `design_key` | smallint | Surrogate key | `1` |
| `allocation` | text | How participants are assigned to arms | `Randomized`, `Non-randomized`, `Not applicable`, `Unknown` |
| `intervention_model` | text | Structure of the arms | `Parallel`, `Single group`, `Crossover`, `Sequential`, `Factorial` |
| `primary_purpose` | text | Main purpose of the trial | `Treatment`, `Prevention`, `Diagnostic`, `Supportive care`, `Basic science` |
| `masking` | text | Who does not know the assigned intervention | `None (open label)`, `Single`, `Double`, `Triple`, `Quadruple` |
| `blinding` | text | Blinded or open label | `Blinded`, `Open label`, `Unknown` |

### `dim_population`: Eligible population (junk)

One row per combination of eligibility attributes. 70 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `population_key` | smallint | Surrogate key | `1` |
| `sex` | text | Eligible sex | `All`, `Female`, `Male`, `Unknown` |
| `age_groups` | text | Eligible age groups | `Adults + Older adults`, `Children`, `Children + Adults + Older adults` |
| `includes_children` | boolean | Under 18 eligible | `false` |
| `includes_adults` | boolean | 18 to 64 eligible | `true` |
| `includes_older_adults` | boolean | 65 or over eligible | `true` |
| `healthy_volunteers` | text | Whether healthy volunteers are accepted | `Accepted`, `Not accepted`, `Unknown` |
| `min_age_band` | text | Band of the minimum eligible age | `No minimum`, `Under 18`, `18 to 64`, `65 or over` |

### `dim_intervention_profile`: Intervention profile (junk)

One row per combination of intervention types that occurs in the data. 254
rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `intervention_profile_key` | smallint | Surrogate key | `1` |
| `profile_name` | text | Intervention types of the trial, in alphabetical order | `Drug`, `Drug + Procedure`, `Behavioral + Device` |
| `profile_group` | text | The single type, or `Several types` | `Drug`, `Device`, `Several types` |
| `n_types` | smallint | Number of intervention types, 1 to 6 | `2` |
| `has_drug`, `has_biological`, `has_device`, `has_procedure`, `has_radiation`, `has_behavioral`, `has_dietary_supplement`, `has_diagnostic_test`, `has_genetic`, `has_combination_product`, `has_other` | boolean | One flag per intervention type | `true`, `false` |

### `dim_activity_status`: Activity status

Stage of an active trial in a given month. 8 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `activity_status_key` | smallint | Surrogate key | `1` |
| `activity_status` | text | `In treatment` up to the primary completion, `In follow-up` after it | `In treatment`, `In follow-up` |
| `end_date_type` | text | Type of the date that ends the current stage | `Actual`, `Estimated`, `Overdue` (estimate passed, trial still ongoing), `Missing` |
| `description` | text | Meaning of the combination | `Still ongoing after the estimated final completion date` |

### `dim_audit`: Audit (conformed)

Where each fact row comes from and how much the cleaning changed it. 3 rows.

| Attribute | Type | Description | Examples |
|---|---|---|---|
| `audit_key` | smallint | Surrogate key | `1`, `2`, `3` |
| `etl_run_id` | integer | ETL run | `1` |
| `etl_run_timestamp` | timestamp | When the ETL ran | `2026-12-07 16:25:13` |
| `etl_script` | text | Cleaning script | `sql/01_staging/04_clean.sql` |
| `source_name` | text | Source system | `AACT (ClinicalTrials.gov)` |
| `source_snapshot_date` | date | Date of the AACT snapshot | `2026-11-22` |
| `data_quality` | text | Quality of the row | `As in source`, `Corrected`, `Derived` |
| `data_quality_detail` | text | Meaning of the quality | `At least one value of the trial was corrected or completed (see clean.dq_issue)` |

In `fact_trial`, 88,861 trials are `As in source` and 30,079 `Corrected`.
`fact_monthly_activity` and `agg_trials_year` are `Derived`.

---

## 2. Fact tables

Additivity of each measure:

- **Additive**: can be summed over every dimension.
- **Semi-additive**: can be summed over some dimensions but not over others
  (here, not over time).
- **Non-additive**: cannot be summed; used to compute ratios or averages.

### `fact_trial`: Trial life cycle (accumulating snapshot)

**Grain:** one row per trial. 118,940 rows. The five date keys are filled as
each milestone happens (key `0` until then), and the row is rewritten with each
new AACT snapshot.

**Keys**

| Key | References | Notes |
|---|---|---|
| `nct_id` | | Degenerate dimension: ClinicalTrials.gov identifier; primary key |
| `registration_date_key` | `dim_registration_date` | First submission to ClinicalTrials.gov |
| `start_date_key` | `dim_start_date` | Start of the trial |
| `primary_completion_date_key` | `dim_primary_completion_date` | Last participant examined for the primary outcome |
| `completion_date_key` | `dim_completion_date` | Last participant's last visit |
| `results_posted_date_key` | `dim_results_posted_date` | First posting of results; `0` if none |
| `area_group_key` | `dim_therapeutic_area` | |
| `phase_key` | `dim_phase` | |
| `sponsor_key` | `dim_sponsor` | Lead sponsor; sponsor type through `dim_sponsor` |
| `status_key` | `dim_trial_status` | Includes whether each date is actual or estimated |
| `design_key` | `dim_design` | |
| `population_key` | `dim_population` | |
| `intervention_profile_key` | `dim_intervention_profile` | |
| `country_group_key` | `bridge_country_group` | Countries of the trial |
| `condition_group_key` | `bridge_condition_group` | Conditions of the trial |
| `audit_key` | `dim_audit` | |

**Measures**

| Measure | Type | Description | Additivity |
|---|---|---|---|
| `trial_count` | smallint | Always 1; counts trials | Additive |
| `n_sites` | integer | Number of sites of the trial | Additive |
| `participants_actual` | integer | Participants enrolled (enrollment type Actual); NULL otherwise | Additive (check with and without `is_large_enrollment`) |
| `participants_anticipated` | integer | Participants planned (enrollment type Estimated); NULL otherwise | Additive |
| `has_results` | smallint | 1 if results were posted, 0 otherwise | Additive |
| `duration_months` | numeric | Start to final completion, in months, when both dates are actual and the trial was not withdrawn | Non-additive: summed only to compute averages (sum / count) |
| `months_to_results` | numeric | Primary completion to results submission, in months; NULL if results came first or were not submitted | Non-additive: summed only to compute averages |

Through the country, condition and area bridges, multiply by `weight` to keep
the real totals; without the weights, a trial counts once in each of its
countries, conditions or areas.

### `fact_monthly_activity`: Monthly trial activity (periodic snapshot)

**Grain:** one row per month x country x area group x phase x sponsor type x
activity status with at least one active trial. 1,388,118 rows, from January
2012 to October 2026. Rebuilt from the dates and the current status of each
trial, because AACT keeps only the current status.

**Keys**

| Key | References |
|---|---|
| `month_key` | `dim_month` (last day of the month) |
| `country_key` | `dim_country` |
| `area_group_key` | `dim_therapeutic_area` |
| `phase_key` | `dim_phase` |
| `sponsor_type_key` | `dim_sponsor_type` |
| `activity_status_key` | `dim_activity_status` |
| `audit_key` | `dim_audit` |

The primary key is the combination of the six keys other than `audit_key`.

**Measures**

| Measure | Type | Description | Over months | Over countries | Over the other dimensions |
|---|---|---|---|---|---|
| `active_trials` | integer | Trials active in the month (from the start to the final completion) | **Semi-additive**: never sum; use one month or the average | Counts participations, not distinct trials | Additive |
| `trials_started` | integer | Trials that started in the month | Additive | Counts participations, not distinct trials | Additive |
| `trials_completed` | integer | Trials with status Completed, in the month of their actual final completion | Additive | Counts participations, not distinct trials | Additive |

A trial with sites in three countries counts once in each country. To count
distinct trials over several countries, use `fact_trial`.

### `agg_trials_year`: Yearly trial summary (aggregate)

**Grain:** one row per start year x area group x sponsor type x phase. 3,405
rows. Computed from `fact_trial`; every measure is a sum or a count, so it
stays correct at any level. Averages and rates are computed when querying.

**Keys**

| Key | References |
|---|---|
| `start_year_key` | `dim_year` (31 December of the start year) |
| `area_group_key` | `dim_therapeutic_area` |
| `sponsor_type_key` | `dim_sponsor_type` |
| `phase_key` | `dim_phase` |
| `audit_key` | `dim_audit` |

**Measures (all additive)**

| Measure | Type | Description |
|---|---|---|
| `n_trials` | integer | Trials started in the year |
| `n_sites` | integer | Sites of those trials |
| `participants_actual` | bigint | Actual participants |
| `participants_anticipated` | bigint | Anticipated participants |
| `n_large_enrollment` | integer | Trials with more than 100,000 participants |
| `participants_actual_large` | bigint | Actual participants of those trials only |
| `participants_anticipated_large` | bigint | Anticipated participants of those trials only |
| `n_completed` | integer | Trials with status Completed |
| `n_completed_with_results` | integer | Completed trials with results posted |
| `n_with_results` | integer | Trials with results posted (any status) |
| `sum_duration_months` | numeric | Sum of the known durations |
| `n_with_duration` | integer | Trials with a known duration |
| `sum_months_to_results` | numeric | Sum of the months to results |
| `n_with_months_to_results` | integer | Trials with a known time to results |

**Derived indicators (computed when querying, never stored)**

| Indicator | Formula |
|---|---|
| Results reporting rate | `n_completed_with_results / n_completed` |
| Average duration (months) | `sum_duration_months / n_with_duration` |
| Average months to results | `sum_months_to_results / n_with_months_to_results` |
| Average sites per trial | `n_sites / n_trials` |
| Participants without the very large trials | `participants_actual - participants_actual_large` |
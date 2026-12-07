# Dimensions

Builds the dimensions and bridge tables of the warehouse (schema `dw`) from the
cleaned data (schema `clean`, see `sql/01_staging/README.md`).


## Files and tables

| File | Tables | Rows | Used by |
|---|---|---:|---|
| `01_dim_date.sql` | `dim_date` (+ 5 role views, `dim_month`, `dim_year`) | 24,472 | all three facts |
| `02_dim_therapeutic_area.sql` | `dim_therapeutic_area`, `bridge_area_group`, `dim_area` | 15 / 32 / 4 | all three facts |
| `03_dim_phase.sql` | `dim_phase` | 9 | all three facts |
| `04_dim_sponsor.sql` | `dim_sponsor_type`, `dim_sponsor` | 8 / 18,420 | all three facts / `fact_trial` |
| `05_dim_audit.sql` | `dim_audit` | 3 | all three facts |
| `06_dim_country.sql` | `dim_country`, `bridge_country_group` | 194 / 80,001 | `fact_trial` (bridge), `fact_monthly_activity` |
| `07_dim_condition.sql` | `dim_condition`, `bridge_condition_group` | 3,931 / 100,488 | `fact_trial` |
| `08_junk_dimensions.sql` | `dim_trial_status`, `dim_design`, `dim_population`, `dim_intervention_profile` | 89 / 529 / 70 / 254 | `fact_trial` |
| `09_dim_activity_status.sql` | `dim_activity_status` | 8 | `fact_monthly_activity` |
| `10_check_dimensions.sql` | checks | | |

## Main attributes

| Dimension | Attributes |
|---|---|
| Date | day, day of week, month, year-month, quarter, semester, year, month end, year end, before / after the US Final Rule (18 Jan 2017) |
| Therapeutic area | area group name (e.g. `Cardiovascular + Neurology`), number of areas, multi-area, one flag per area |
| Area | area name, MeSH term used to define the scope |
| Phase | phase, stage (phase 1/2 counted as phase 2, phase 2/3 as phase 3), order, drug phase or not |
| Sponsor type | agency class, sponsor type, sector (industry, government, academic and non-profit) |
| Sponsor | name, parent group (e.g. all Janssen companies under Johnson & Johnson), sponsor type, sector |
| Audit | ETL run and time, source and snapshot date, data quality (as in source, corrected, derived) |
| Country | name, ISO code, region, income group |
| Condition | MeSH term, tree number, MeSH category (e.g. Neoplasms) |
| Trial status | status, status group (ongoing, completed, stopped or suspended, unknown), enrollment type (actual / estimated), enrollment size (up to 100,000 / over 100,000 / missing), type of the start, primary completion and completion dates (actual / estimated / missing) |
| Design | allocation, intervention model, purpose, masking, blinded or open label |
| Population | sex, age groups (children, adults, older adults), healthy volunteers, minimum age band |
| Intervention profile | combination of intervention types (e.g. `Drug + Procedure`), group, number of types, one flag per type |
| Activity status | in treatment / in follow-up, end date actual / estimated / overdue (estimate passed, trial still ongoing) / missing |

## Design decisions

- **Surrogate keys.** Every dimension has an integer key; codes from the source
  are kept as attributes (e.g. `phase_code`, `agency_class`).
- **Date.** One row per day plus row `0` = "No date", used when a date is
  missing or the event has not happened (e.g. results not posted), so the fact
  table never has a NULL date key.
  - The five dates of `fact_trial` are **role-playing views** of `dim_date`
    (`dim_registration_date`, `dim_start_date`, `dim_primary_completion_date`,
    `dim_completion_date`, `dim_results_posted_date`), with every column renamed.
  - `dim_month` and `dim_year` are **shrunken rollup views**: the last day of
    each month / year, with only the attributes of that level. The monthly
    snapshot and the yearly aggregate point to them.
- **Shrunken rollup of Sponsor.** `dim_sponsor_type` has the same values as the
  type columns of `dim_sponsor`, so the three fact tables can be compared by
  sponsor type.
- **Junk dimensions.** Status, design, population and intervention profile
  keep only the combinations of values that occur in the data.
- **Groups and bridges.** A trial can have several areas, countries and
  conditions. `fact_trial` points to a group (the trial's combination), and the
  bridge links the group to its members with a weight that sums to 1:
  - weighted queries (`x weight`) split each trial among its members, so totals
    are not double counted (e.g. trials by country, weighted by share of sites);
  - unweighted queries count every trial in each member (e.g. trials run in
    each country); their total is larger than the number of trials.
- **Keys of each trial.** The files also create `clean.key_<dimension>`
  tables with the key of every trial, used to load the fact tables.

## External data: region and income group of each country

AACT gives only the country name. The ISO code, region and income group come
from the World Bank country classification
([API](https://api.worldbank.org/v2/country?format=json&per_page=400),
[documentation](https://datahelpdesk.worldbank.org/knowledgebase/articles/906519-world-bank-country-and-lending-groups)),
retrieved on 2026-12-01 and stored in `06_dim_country.sql`
(`clean.country_reference`).

- 185 of the 193 countries were matched with the World Bank list, most by
  name and some by hand (e.g. `South Korea` = `Korea, Rep.`, `Jersey` =
  `Channel Islands`).
- 8 territories are not listed on their own and were added by hand: the French
  overseas departments (French Guiana, Guadeloupe, Martinique, Reunion) take
  France's income group and the region where they are; Taiwan is high income
  in the World Bank classification table; Holy See, Montserrat and Niue have
  no income group (`Not classified`).
- The 7,758 trials without sites have country, region and income group
  `Unknown`.
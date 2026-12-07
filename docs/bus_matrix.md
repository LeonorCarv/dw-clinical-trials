# Dimensional bus matrix

The warehouse supports three business processes. Each row is a fact table and
each column is a dimension. A mark means the fact table uses the dimension,
and the text says at which level.

## Business processes

| Business process | Fact table | Type | Grain | Rows |
|---|---|---|---|---:|
| Trial life cycle | `fact_trial` | Accumulating snapshot | One trial | 118,940 |
| Monthly trial activity | `fact_monthly_activity` | Periodic snapshot | Month x country x area group x phase x sponsor type x activity status | 1,388,118 |
| Yearly trial summary | `agg_trials_year` | Aggregate of `fact_trial` | Start year x area group x sponsor type x phase | 3,405 |

## Matrix

| Dimension | `fact_trial` | `fact_monthly_activity` | `agg_trials_year` | Conformed |
|---|:---:|:---:|:---:|:---:|
| **Date** | X (day, 5 roles) | X (month, `dim_month`) | X (year, `dim_year`) | Yes |
| **Therapeutic area** | X (area group) | X (area group) | X (area group) | Yes |
| **Phase** | X | X | X | Yes |
| **Sponsor type** | X (through `dim_sponsor`) | X | X | Yes |
| **Audit** | X | X | X | Yes |
| **Country** | X (group, `bridge_country_group`) | X (one country) | | Yes (first two) |
| Sponsor | X | | | |
| Condition | X (group, `bridge_condition_group`) | | | |
| Trial status | X | | | |
| Design | X | | | |
| Population | X | | | |
| Intervention profile | X | | | |
| Activity status | | X | | |

**Five conformed dimensions are shared by the three fact tables**: Date,
Therapeutic area, Phase, Sponsor type and Audit. Country is shared by the two
detailed fact tables. These are the dimensions on which the fact tables can be
compared and combined (drill-across, see `sql/04_queries/12_drill_across.sql`).

## How the dimensions conform

- **Date.** One table, `dim_date`, at day level. `fact_trial` uses it in five
  roles (registration, start, primary completion, completion and results
  posted) through views with renamed columns. `dim_month` and `dim_year` are
  shrunken rollup views of the same table: the last day of each month or year,
  with only the attributes of that level. So month, quarter, year and
  `final_rule_period` have the same values in the three fact tables.
- **Sponsor type.** `dim_sponsor_type` is a shrunken rollup of `dim_sponsor`:
  it holds the same agency class, sponsor type and sector, and every sponsor
  points to its sponsor type (`dim_sponsor.sponsor_type_key`). `fact_trial`
  reaches it through the sponsor; the other two fact tables use it directly.
- **Therapeutic area.** The three fact tables point to the same area group
  (e.g. `Cardiovascular + Neurology`). `bridge_area_group` links each group to
  the single areas of `dim_area`, with a weight of 1 / number of areas.
- **Country.** `fact_monthly_activity` has one country per row (the country is
  part of its grain). `fact_trial` points to the trial's group of countries,
  and `bridge_country_group` links the group to `dim_country`, with each
  country's share of the trial's sites as weight.
- **Phase and Audit** are the same tables in the three fact tables.

## Dimensions not shared

- **Sponsor, Condition, Trial status, Design, Population and Intervention
  profile** describe a single trial and only make sense at the trial grain.
  Adding them to the monthly snapshot would multiply its rows (it already has
  1.4 million) for little analytical gain.
- **Activity status** describes the state of a trial in a given month
  (in treatment or in follow-up, and whether the end date is actual,
  estimated, overdue or missing), so it only exists in the monthly snapshot.
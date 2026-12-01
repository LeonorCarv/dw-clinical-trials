# Fact tables

Builds the three fact tables of the warehouse (schema `dw`) from the cleaned
data and the dimensions (`sql/02_dimensions/`).


## Tables

| Table | Type | Grain | Rows |
|---|---|---|---:|
| `fact_trial` | Accumulating snapshot | One trial | 118,940 |
| `fact_monthly_activity` | Periodic snapshot | Month x country x area group x phase x sponsor type x activity status | 1,291,121 |
| `agg_trials_year` | Aggregate of `fact_trial` | Start year x area group x sponsor type x phase | 3,405 |

### `fact_trial`

- **Keys:** five dates (registration, start, primary completion, completion,
  results posted; key `0` while the milestone has not happened), area group,
  phase, sponsor, status, design, population, intervention profile, country
  group, condition group, audit. `nct_id` is a degenerate dimension.
- **Measures (additive):**
  - `trial_count` (always 1);
  - `n_sites`;
  - `participants_actual`, `participants_anticipated`;
  - `has_results` (1 / 0).
- **Measures summed only to compute averages:**
  - `duration_months`: start to completion, both actual;
  - `months_to_results`: primary completion to results submission.

### `fact_monthly_activity`

AACT keeps only the current status of each trial, so the monthly picture is
rebuilt from the trial dates:

- A trial is active from its start month to its final completion month (or
  primary completion, if the final one is missing).
- It is in treatment up to the primary completion and in follow-up after it.
  The activity status also says if that end date is actual, estimated or
  missing.
- Withdrawn and not-yet-recruiting trials are left out, because they never
  started.
- The months run up to October 2026, the last full month before the AACT
  snapshot.

Measures:

| Measure | Type | How to use it |
|---|---|---|
| `active_trials` | **Semi-additive** | Sum over area, phase, sponsor type and activity status. Over months, use the average or one month, never the sum (like a bank balance). Not additive over countries either: a trial runs in several countries |
| `trials_started` | Additive flow | Sum over anything, including months |
| `trials_completed` | Additive flow | Sum over anything (completions with an actual or estimated date, see activity status) |

Like `active_trials`, the flows count a trial once in each of its countries.

### `agg_trials_year`

`fact_trial` summed to start year x area group x sponsor type x phase. It uses
the shrunken dimensions `dim_year` and `dim_sponsor_type`. Every measure is a
sum or a count; averages and rates are computed when querying:

- results reporting rate = `n_completed_with_results / n_completed`;
- average duration = `sum_duration_months / n_with_duration`;
- average months to results = `sum_months_to_results / n_with_months_to_results`;
- average sites per trial = `n_sites / n_trials`.

## Query examples

Results reporting rate of completed trials by start year (aggregate). Recent
trials have had less time to post results, so the rate falls at the end:

```sql
SELECT y.year,
       round(100.0 * sum(g.n_completed_with_results) / sum(g.n_completed), 1) AS pct_with_results
FROM dw.agg_trials_year g
JOIN dw.dim_year y ON y.year_key = g.start_year_key
GROUP BY y.year
ORDER BY y.year;
```

Average number of active trials per month in Portugal, by year (semi-additive:
sum within the month, then average over months):

```sql
SELECT m.year, round(avg(x.active)) AS avg_active_trials
FROM (SELECT f.month_key, sum(f.active_trials) AS active
      FROM dw.fact_monthly_activity f
      JOIN dw.dim_country c USING (country_key)
      WHERE c.country_name = 'Portugal'
      GROUP BY f.month_key) x
JOIN dw.dim_month m USING (month_key)
GROUP BY m.year
ORDER BY m.year;
```

Trials by country through the bridge. Weighted, each trial is split among
its countries by share of sites, and the total is 118,940. Unweighted, it
counts the trials with sites in each country:

```sql
SELECT c.country_name,
       round(sum(b.weight)) AS trials_weighted,
       count(*)             AS trials_with_sites
FROM dw.fact_trial f
JOIN dw.bridge_country_group b USING (country_group_key)
JOIN dw.dim_country c USING (country_key)
GROUP BY c.country_name
ORDER BY trials_weighted DESC;
```

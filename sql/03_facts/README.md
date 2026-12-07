# Fact tables

Builds the three fact tables of the warehouse (schema `dw`) from the cleaned
data and the dimensions (`sql/02_dimensions/`).


## Tables

| Table | Type | Grain | Rows |
|---|---|---|---:|
| `fact_trial` | Accumulating snapshot | One trial | 118,940 |
| `fact_monthly_activity` | Periodic snapshot | Month x country x area group x phase x sponsor type x activity status | 1,388,118 |
| `agg_trials_year` | Aggregate of `fact_trial` | Start year x area group x sponsor type x phase | 3,405 |

### `fact_trial`

- **Keys:** five dates (registration, start, primary completion, completion,
  results posted; key `0` while the milestone has not happened), area group,
  phase, sponsor, status, design, population, intervention profile, country
  group, condition group, audit. `nct_id` is a degenerate dimension.
- **Actual or estimated dates:** a date can be a plan, even in the past (e.g. a
  recruiting trial whose completion was estimated for 2020). `dim_trial_status`
  says, for the start, primary completion and completion dates, whether each
  is actual, estimated or missing: filter on it to count only actual events.
- **Measures (additive):** one row per trial, so they can be summed over any
  dimension of the star. Through the country, condition and area bridges,
  sum them with the weights to keep the real totals; without the weights a
  trial counts in each of its countries, conditions or areas.
  - `trial_count` (always 1);
  - `n_sites`;
  - `participants_actual`, `participants_anticipated`;
  - `has_results` (1 / 0).
- **Measures summed only to compute averages:**
  - `duration_months`: start to completion, both actual;
  - `months_to_results`: primary completion to results submission.

### `fact_monthly_activity`

AACT keeps only the current status of each trial, so the monthly picture is
rebuilt from the trial dates and the current status. The period of each trial
is kept in `clean.trial_activity_period` (one row per trial), so every rule
can be checked trial by trial.

- **Trials left out:** withdrawn and not-yet-recruiting trials (they never
  started), and trials with status Unknown whose start date is only an
  estimate (nobody confirmed that they started; this includes 634 older
  records whose start came after their last update, see the cleaning rules):
  11,955 in all.
- A trial is active from its start month to its final completion month (or
  primary completion, if the final one is missing). It is in treatment up to
  the primary completion and in follow-up after it.
- **Ongoing trials** (recruiting, active not recruiting, enrolling by
  invitation, suspended) are still active at the snapshot date. When one of
  their dates is an estimate that has already passed, or is missing, the
  period is extended to the last month. Example: NCT02932007 is recruiting,
  but its completion was estimated for September 2020; it stays active up to
  October 2026. 3,392 ongoing trials have a passed completion estimate.
- Other trials end at their date. For status Unknown (not verified for two
  years) an estimated date is the best information, so it is used.
- The activity status says whether the date that ends the current period is
  actual, estimated, overdue (an estimate already passed, trial still ongoing)
  or missing.
- The months run up to October 2026, the last full month before the AACT
  snapshot.

Measures:

| Measure | What it counts | Over months | Over countries | Over area group, phase, sponsor type, activity status |
|---|---|---|---|---|
| `active_trials` | Trials active in the month | **Semi-additive**: never sum; use the average or one month (like a bank balance) | Not additive for distinct trials | Additive |
| `trials_started` | Trials that started in the month | Additive | Not additive for distinct trials | Additive |
| `trials_completed` | Trials with status Completed, in the month of their actual final completion date (see below) | Additive | Not additive for distinct trials | Additive |

**Which completions are counted.** A completion is counted only when the
status confirms it and its date is known:

- terminated trials are not completions;
- trials with status Unknown are not counted: the status never confirmed that
  they finished (in the source, none has an actual completion date);
- 157 completed trials have no final completion date in the source. They are
  not counted: the primary completion is not a good substitute (among
  completed trials with both dates, they fall in the same month only 57% of
  the time, and the final date is 4.4 months later on average). These trials
  still count as completed in `fact_trial` and `agg_trials_year`, which do not
  need the date, and their active period ends at the primary completion.

**Countries.** The country is part of the grain, so a trial is counted once
in each of its countries. Example: a trial that started in January with sites
in Portugal, Spain and France has `trials_started` = 1 in each country; the
sum over the three countries is 3 trial-country participations, but only 1
distinct trial.

- Summing over countries is correct only to count **participations of trials
  by country** (e.g. trials with sites in the EU countries, counted per
  country).
- To count **distinct trials** over several countries (a region, an income
  group, the whole world), do not sum this table over countries: use
  `fact_trial` (e.g. trials started per month with `start_date_key`, or per
  country through `bridge_country_group` with the weights).

### `agg_trials_year`

`fact_trial` summed to start year x area group x sponsor type x phase. It uses
the shrunken dimensions `dim_year` and `dim_sponsor_type`. Every measure is a
sum or a count; averages and rates are computed when querying:

- results reporting rate = `n_completed_with_results / n_completed`;
- average duration = `sum_duration_months / n_with_duration`;
- average months to results = `sum_months_to_results / n_with_months_to_results`;
- average sites per trial = `n_sites / n_trials`;
- participants without the very large trials =
  `participants_actual - participants_actual_large` (and the same for the
  anticipated participants).

The 105 trials with more than 100,000 participants (`n_large_enrollment`) are
0.09% of the trials but 35.6 of the 62.5 million actual participants. The
`_large` columns keep their participants apart, so that totals and averages
of participants can be reported with and without them. In `fact_trial`, the
same trials are selected with `dim_trial_status.is_large_enrollment`.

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
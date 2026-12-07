-- =============================================================================
-- 12_drill_across.sql
-- Question:   how did trial starts and first postings of results on
--             ClinicalTrials.gov change month by month in Portugal?
-- Use:        follow, side by side, the trials that start and the results
--             that are posted, for trials with sites in Portugal
-- Technique:  DRILL-ACROSS between two fact tables with different grains,
--             through conformed dimensions (time and country)
--
-- Sources:
--   fact_monthly_activity: trials started in the month, by country
--   fact_trial: one trial per row, with the date its results were first
--               posted; the country comes from bridge_country_group
--
--   * Aggregate EACH fact table SEPARATELY and only then join the results.
--     Never join the two fact tables directly.
--   * 'trials_with_first_results' counts trials whose FIRST results posted
--     date falls in the month; it does not count papers, nor the rows of the
--     results tables.
--   * These are two different flows: the trials that started in a month are
--     NOT necessarily the ones that posted results in that month.
--   * The data covers only the trials in scope (start between 2012 and 2024),
--     not every trial in the country.
--   * Country means that the trial has sites there, not the country that
--     submitted the results. In Portugal, each trial counts once.
-- =============================================================================

-- 1) Main analysis: join two monthly series aggregated beforehand.
WITH months AS (
    SELECT month_key, year_month
    FROM dw.dim_month
    WHERE year_month BETWEEN '2022-01' AND '2024-12'
),
starts_by_month AS (
    SELECT
        f.month_key,
        SUM(f.trials_started)::bigint AS trials_started
    FROM dw.fact_monthly_activity AS f
    JOIN dw.dim_country AS c
      ON c.country_key = f.country_key
    WHERE c.country_name = 'Portugal'
      AND f.month_key BETWEEN 20220131 AND 20241231
    GROUP BY f.month_key
),
results_by_month AS (
    SELECT
        d.year_month,
        COUNT(*)::bigint AS trials_with_first_results
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
    JOIN dw.dim_country AS c
      ON c.country_key = b.country_key
    JOIN dw.dim_date AS d
      ON d.date_key = f.results_posted_date_key
    WHERE c.country_name = 'Portugal'
      AND f.has_results = 1
      AND d.full_date >= DATE '2022-01-01'
      AND d.full_date <  DATE '2025-01-01'
    GROUP BY d.year_month
)
SELECT
    m.year_month,
    COALESCE(s.trials_started, 0)            AS trials_started,
    COALESCE(r.trials_with_first_results, 0) AS trials_with_first_results
FROM months AS m
LEFT JOIN starts_by_month AS s
  ON s.month_key = m.month_key
LEFT JOIN results_by_month AS r
  ON r.year_month = m.year_month
ORDER BY m.month_key;

-- 2) Check against schema clean, for the same period and country.
-- Expected: started_ok = t; results_ok = t.
-- The total of starts must be 281, as in query 06.
WITH totals_dw AS (
    SELECT
        (SELECT COALESCE(SUM(f.trials_started), 0)::bigint
         FROM dw.fact_monthly_activity AS f
         JOIN dw.dim_country AS c USING (country_key)
         WHERE c.country_name = 'Portugal'
           AND f.month_key BETWEEN 20220131 AND 20241231
        ) AS started_dw,
        (SELECT COUNT(*)::bigint
         FROM dw.fact_trial AS f
         JOIN dw.bridge_country_group AS b
           ON b.country_group_key = f.country_group_key
         JOIN dw.dim_country AS c
           ON c.country_key = b.country_key
         JOIN dw.dim_date AS d
           ON d.date_key = f.results_posted_date_key
         WHERE c.country_name = 'Portugal'
           AND f.has_results = 1
           AND d.full_date >= DATE '2022-01-01'
           AND d.full_date <  DATE '2025-01-01'
        ) AS results_dw
),
totals_clean AS (
    SELECT
        (SELECT COUNT(*)::bigint
         FROM clean.trial_activity_period AS p
         JOIN clean.trial_country AS tc USING (nct_id)
         WHERE tc.country = 'Portugal'
           AND p.start_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS started_clean,
        (SELECT COUNT(*)::bigint
         FROM clean.trial AS t
         JOIN clean.trial_country AS tc USING (nct_id)
         WHERE tc.country = 'Portugal'
           AND t.has_results IS TRUE
           AND t.results_first_posted_date >= DATE '2022-01-01'
           AND t.results_first_posted_date <  DATE '2025-01-01'
        ) AS results_clean
)
SELECT
    d.started_dw,
    c.started_clean,
    d.started_dw = c.started_clean AS started_ok,
    d.results_dw,
    c.results_clean,
    d.results_dw = c.results_clean AS results_ok
FROM totals_dw AS d
CROSS JOIN totals_clean AS c;
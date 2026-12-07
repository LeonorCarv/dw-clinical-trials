-- =============================================================================
-- 05_monthly_activity.sql
-- Question:   how did the monthly clinical trial activity in Portugal change?
-- Use:        follow the intensity of clinical research over time
-- Source:     dw.fact_monthly_activity (periodic snapshot), dim_month, dim_country
-- Techniques: GROUP BY, window AVG() OVER (moving average), LAG() OVER,
--             month-on-month change
--
--   active_trials is SEMI-ADDITIVE: summing the rows of one month and one
--   country is correct (different phases, statuses, ...), but summing over
--   months does NOT give the number of distinct trials.
--   The monthly activity was REBUILT from the dates and current status of
--   the trials; AACT does not record it month by month.
-- =============================================================================

WITH monthly_activity AS (
    SELECT
        m.month_key,
        m.year_month,
        SUM(f.active_trials)::bigint AS active_trials
    FROM dw.fact_monthly_activity AS f
    JOIN dw.dim_month AS m
      ON m.month_key = f.month_key
    JOIN dw.dim_country AS c
      ON c.country_key = f.country_key
    WHERE c.country_name = 'Portugal'
      AND m.year_month BETWEEN '2023-01' AND '2026-10'
    GROUP BY m.month_key, m.year_month
),
evolution AS (
    SELECT
        month_key,
        year_month,
        active_trials,
        LAG(active_trials) OVER (ORDER BY month_key) AS active_previous_month,
        AVG(active_trials) OVER (
            ORDER BY month_key
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS moving_average,
        COUNT(*) OVER (
            ORDER BY month_key
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS months_in_average
    FROM monthly_activity
)
SELECT
    year_month,
    active_trials,
    active_trials - active_previous_month AS change_from_previous_month,
    ROUND(
        100.0 * (active_trials - active_previous_month)
        / NULLIF(active_previous_month, 0), 1
    ) AS pct_change,
    CASE WHEN months_in_average = 3
         THEN ROUND(moving_average, 1)
    END AS moving_average_3_months
FROM evolution
ORDER BY month_key;

-- Check: active trials in Portugal in October 2026, from the fact table and
-- from the list of trial x country periods in schema clean. Both must match.
SELECT
    (SELECT SUM(f.active_trials)
     FROM dw.fact_monthly_activity f
     JOIN dw.dim_country c USING (country_key)
     WHERE c.country_name = 'Portugal'
       AND f.month_key = 20261031) AS snapshot_october_2026,
    (SELECT COUNT(*)
     FROM clean.trial_activity_period p
     JOIN clean.trial_country tc USING (nct_id)
     WHERE tc.country = 'Portugal'
       AND p.start_month <= DATE '2026-10-01'
       AND p.end_month >= DATE '2026-10-01') AS clean_october_2026;
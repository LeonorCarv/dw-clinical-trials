-- =============================================================================
-- 06_starts_completions.sql
-- Question:   how many trials started and finished each month in Portugal?
-- Use:        compare the flow of new trials with confirmed completions
-- Source:     dw.fact_monthly_activity, dim_month, dim_country
-- Techniques: GROUP BY, additive measures, SUM() OVER (running totals)
--
--   The project only includes trials started between 2012 and 2024, so the
--   query looks at 2022-2024.
--   trials_completed counts only confirmed completions (status COMPLETED and
--   an ACTUAL final date); early terminations and completions without an
--   actual final date are not counted.
--   Flow measures are additive over time.
-- =============================================================================

WITH monthly_flows AS (
    SELECT
        m.month_key,
        m.year_month,
        COALESCE(SUM(f.trials_started), 0)::bigint   AS trials_started,
        COALESCE(SUM(f.trials_completed), 0)::bigint AS trials_completed
    FROM dw.dim_month AS m
    JOIN dw.dim_country AS c
      ON c.country_name = 'Portugal'
    LEFT JOIN dw.fact_monthly_activity AS f
      ON f.month_key = m.month_key
     AND f.country_key = c.country_key
    WHERE m.year_month BETWEEN '2022-01' AND '2024-12'
    GROUP BY m.month_key, m.year_month
)
SELECT
    year_month,
    trials_started,
    trials_completed,
    trials_started - trials_completed AS monthly_balance,
    SUM(trials_started) OVER (
        ORDER BY month_key
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS started_running_total,
    SUM(trials_completed) OVER (
        ORDER BY month_key
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS completed_running_total
FROM monthly_flows
ORDER BY month_key;


-- Check: totals for Portugal in 2022-2024, from the fact table and from the
-- dates and statuses of the trials in schema clean.
WITH period AS (
    SELECT
        MIN(m.month_key) AS first_month_key,
        MAX(m.month_key) AS last_month_key
    FROM dw.dim_month m
    WHERE m.year_month BETWEEN '2022-01' AND '2024-12'
),
snapshot_totals AS (
    SELECT
        COALESCE(SUM(f.trials_started), 0)   AS started_dw,
        COALESCE(SUM(f.trials_completed), 0) AS completed_dw
    FROM dw.fact_monthly_activity f
    JOIN dw.dim_country c ON c.country_key = f.country_key
    CROSS JOIN period p
    WHERE c.country_name = 'Portugal'
      AND f.month_key BETWEEN p.first_month_key AND p.last_month_key
),
clean_totals AS (
    SELECT
        COUNT(DISTINCT p.nct_id) FILTER (
            WHERE p.start_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS started_clean,
        COUNT(DISTINCT p.nct_id) FILTER (
            WHERE p.is_completed
              AND p.end_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS completed_clean
    FROM clean.trial_activity_period p
    JOIN clean.trial_country tc USING (nct_id)
    WHERE tc.country = 'Portugal'
)
SELECT
    s.started_dw,
    c.started_clean,
    s.completed_dw,
    c.completed_clean,
    s.started_dw   = c.started_clean   AS started_ok,
    s.completed_dw = c.completed_clean AS completed_ok
FROM snapshot_totals s
CROSS JOIN clean_totals c;
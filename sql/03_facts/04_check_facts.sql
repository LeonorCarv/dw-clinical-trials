-- =============================================================================
-- 04_check_facts.sql
-- Checks the fact tables against the cleaned data. Every row should show
-- ok = true.
-- =============================================================================

WITH cap AS (
    -- last month of the periodic snapshot
    SELECT (date_trunc('month', source_snapshot_date) - interval '1 month')::date AS last_month
    FROM clean.etl_run
),
eligible AS (
    -- trials and countries counted in fact_monthly_activity
    SELECT t.nct_id, tc.country,
           date_trunc('month', t.start_date)::date AS start_month,
           date_trunc('month', coalesce(t.completion_date, t.primary_completion_date, t.start_date))::date AS end_month,
           date_trunc('month', t.completion_date)::date AS completion_month
    FROM clean.trial t
    JOIN clean.trial_country tc USING (nct_id)
    WHERE t.overall_status NOT IN ('WITHDRAWN', 'NOT_YET_RECRUITING')
),
checks (check_name, expected, actual) AS (
    -- fact_trial against clean.trial
    SELECT 'fact_trial: one row per trial',
           (SELECT count(*) FROM clean.trial), (SELECT sum(trial_count) FROM dw.fact_trial)
    UNION ALL
    SELECT 'fact_trial: sites',
           (SELECT sum(n_sites) FROM clean.trial), (SELECT sum(n_sites) FROM dw.fact_trial)
    UNION ALL
    SELECT 'fact_trial: participants actual',
           (SELECT sum(participants_actual) FROM clean.trial), (SELECT sum(participants_actual) FROM dw.fact_trial)
    UNION ALL
    SELECT 'fact_trial: participants anticipated',
           (SELECT sum(participants_anticipated) FROM clean.trial), (SELECT sum(participants_anticipated) FROM dw.fact_trial)
    UNION ALL
    SELECT 'fact_trial: trials with results',
           (SELECT count(*) FROM clean.trial WHERE has_results), (SELECT sum(has_results) FROM dw.fact_trial)
    UNION ALL
    SELECT 'fact_trial: trials without results posted date use key 0',
           (SELECT count(*) FROM clean.trial WHERE results_first_posted_date IS NULL),
           (SELECT count(*) FROM dw.fact_trial WHERE results_posted_date_key = 0)

    -- agg_trials_year against fact_trial
    UNION ALL
    SELECT 'agg: trials',
           (SELECT sum(trial_count) FROM dw.fact_trial), (SELECT sum(n_trials) FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: participants actual',
           (SELECT sum(participants_actual) FROM dw.fact_trial), (SELECT sum(participants_actual) FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: participants anticipated',
           (SELECT sum(participants_anticipated) FROM dw.fact_trial), (SELECT sum(participants_anticipated) FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: completed trials',
           (SELECT count(*) FROM clean.trial WHERE overall_status = 'COMPLETED'), (SELECT sum(n_completed) FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: duration (months x 10)',
           (SELECT sum(duration_months) * 10 FROM dw.fact_trial), (SELECT sum(sum_duration_months) * 10 FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: start years with a different number of trials', 0,
           (SELECT count(*) FROM (
                SELECT d.year, count(*) AS n FROM dw.fact_trial f
                JOIN dw.dim_date d ON d.date_key = f.start_date_key GROUP BY 1) a
            FULL JOIN (
                SELECT y.year, sum(g.n_trials) AS n FROM dw.agg_trials_year g
                JOIN dw.dim_year y ON y.year_key = g.start_year_key GROUP BY 1) b USING (year)
            WHERE a.n IS DISTINCT FROM b.n)

    -- fact_monthly_activity against the trial dates (computed independently)
    UNION ALL
    SELECT 'monthly: trials started (trial x country)',
           (SELECT count(*) FROM eligible), (SELECT sum(trials_started) FROM dw.fact_monthly_activity)
    UNION ALL
    SELECT 'monthly: trials completed (trial x country)',
           (SELECT count(*) FROM eligible, cap WHERE completion_month <= last_month),
           (SELECT sum(trials_completed) FROM dw.fact_monthly_activity)
    UNION ALL
    SELECT 'monthly: active trials in ' || to_char(m, 'YYYY-MM') || ' (trial x country)',
           (SELECT count(*) FROM eligible WHERE start_month <= m AND end_month >= m),
           (SELECT sum(active_trials) FROM dw.fact_monthly_activity
            WHERE month_key = clean.date_key((m + interval '1 month - 1 day')::date))
    FROM unnest(ARRAY[DATE '2012-06-01', DATE '2018-01-01', DATE '2022-03-01', DATE '2026-10-01']) AS m
    UNION ALL
    SELECT 'monthly: last month is the month before the snapshot',
           (SELECT clean.date_key((last_month + interval '1 month - 1 day')::date) FROM cap),
           (SELECT max(month_key) FROM dw.fact_monthly_activity)
    UNION ALL
    SELECT 'monthly: rows with no active trial or more starts than active', 0,
           (SELECT count(*) FROM dw.fact_monthly_activity
            WHERE active_trials < 1 OR trials_started > active_trials OR trials_completed > active_trials)
)
SELECT check_name, expected, actual, expected = actual AS ok
FROM checks;

-- Size of the fact tables
SELECT 'fact_trial' AS table_name, count(*) AS n_rows FROM dw.fact_trial
UNION ALL SELECT 'fact_monthly_activity', count(*) FROM dw.fact_monthly_activity
UNION ALL SELECT 'agg_trials_year',       count(*) FROM dw.agg_trials_year;

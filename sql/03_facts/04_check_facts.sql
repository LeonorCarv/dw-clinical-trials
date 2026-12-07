-- =============================================================================
-- 04_check_facts.sql
-- Checks the fact tables against the cleaned data. Every row should show
-- ok = true.
-- =============================================================================

WITH cap AS (
    -- snapshot date and last month of the periodic snapshot
    SELECT source_snapshot_date AS snapshot_date,
           (date_trunc('month', source_snapshot_date) - interval '1 month')::date AS last_month
    FROM clean.etl_run
),
expected_trial AS (
    -- The rules of fact_monthly_activity, written again here from clean.trial
    -- (independently of clean.trial_activity_period).
    SELECT t.nct_id,
           date_trunc('month', t.start_date)::date AS start_month,
           -- last month in which the trial is active (capped at the last month)
           least(c.last_month,
                 CASE WHEN t.overall_status IN ('RECRUITING', 'ACTIVE_NOT_RECRUITING',
                                                'ENROLLING_BY_INVITATION', 'SUSPENDED')
                       AND (t.completion_date IS NULL
                            OR (t.completion_date_type = 'ESTIMATED' AND t.completion_date < c.snapshot_date))
                      THEN c.last_month
                      ELSE date_trunc('month', coalesce(t.completion_date, t.primary_completion_date,
                                                        t.start_date))::date
                 END) AS last_active_month,
           -- month of a confirmed completion with a known actual final date
           -- (NULL otherwise)
           CASE WHEN t.overall_status = 'COMPLETED' AND t.completion_date_type = 'ACTUAL'
                THEN date_trunc('month', t.completion_date)::date
           END AS completion_month
    FROM clean.trial t
    CROSS JOIN cap c
    WHERE t.overall_status NOT IN ('WITHDRAWN', 'NOT_YET_RECRUITING')
      AND (t.overall_status <> 'UNKNOWN' OR t.start_date_type = 'ACTUAL')
),
eligible AS (
    -- trials and countries counted in fact_monthly_activity
    SELECT e.*, tc.country
    FROM expected_trial e
    JOIN clean.trial_country tc USING (nct_id)
),
period AS (
    SELECT p.*, t.primary_completion_date, t.primary_completion_date_type,
           t.completion_date, t.completion_date_type, c.snapshot_date, c.last_month
    FROM clean.trial_activity_period p
    JOIN clean.trial t USING (nct_id)
    CROSS JOIN cap c
),
status_by_month AS (
    -- active trials per month and activity status: from the periods vs the fact
    SELECT m, a.activity_status_key, coalesce(x.n, 0) AS expected, coalesce(f.n, 0) AS actual
    FROM unnest(ARRAY[DATE '2018-01-01', DATE '2026-10-01']) AS m
    CROSS JOIN dw.dim_activity_status a
    LEFT JOIN LATERAL (
        SELECT count(*) AS n
        FROM period p
        JOIN clean.trial_country tc USING (nct_id)
        WHERE p.start_month <= m AND least(p.end_month, p.last_month) >= m
          AND a.activity_status = CASE WHEN m <= p.treatment_end_month THEN 'In treatment' ELSE 'In follow-up' END
          AND a.end_date_type   = CASE WHEN m <= p.treatment_end_month THEN p.treatment_end_type ELSE p.end_type END
    ) x ON true
    LEFT JOIN LATERAL (
        SELECT sum(active_trials) AS n
        FROM dw.fact_monthly_activity f
        WHERE f.month_key = clean.date_key((m + interval '1 month - 1 day')::date)
          AND f.activity_status_key = a.activity_status_key
    ) f ON true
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
    SELECT 'agg: trials with more than 100,000 participants',
           (SELECT count(*) FROM clean.trial WHERE is_large_enrollment),
           (SELECT sum(n_large_enrollment) FROM dw.agg_trials_year)
    UNION ALL
    SELECT 'agg: participants actual of trials with more than 100,000',
           (SELECT sum(participants_actual) FROM clean.trial WHERE is_large_enrollment),
           (SELECT sum(participants_actual_large) FROM dw.agg_trials_year)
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

    -- Rules of the monthly snapshot, trial by trial
    UNION ALL
    SELECT 'monthly rule: trials in the snapshot (no withdrawn, not yet recruiting, unconfirmed start)',
           (SELECT count(*) FROM expected_trial), (SELECT count(*) FROM clean.trial_activity_period)
    UNION ALL
    SELECT 'monthly rule: ongoing trials still active in the last month',
           (SELECT count(*) FROM period WHERE is_ongoing),
           (SELECT count(*) FROM period WHERE is_ongoing AND end_month >= last_month)
    UNION ALL
    SELECT 'monthly rule: ongoing trials counted as completed', 0,
           (SELECT count(*) FROM period WHERE is_ongoing AND is_completed)
    UNION ALL
    SELECT 'monthly rule: completions without status Completed or an actual final date', 0,
           (SELECT count(*) FROM period WHERE is_completed
              AND NOT (overall_status = 'COMPLETED' AND completion_date IS NOT NULL
                       AND completion_date_type = 'ACTUAL'))
    UNION ALL
    SELECT 'monthly rule: completed trials without a final date not counted as completions',
           (SELECT count(*) FROM expected_trial e JOIN clean.trial t USING (nct_id)
            WHERE t.overall_status = 'COMPLETED' AND t.completion_date IS NULL),
           (SELECT count(*) FROM period WHERE overall_status = 'COMPLETED' AND NOT is_completed)
    UNION ALL
    SELECT 'monthly rule: example NCT02060006 (status Unknown, last updated before it started) not completed',
           1, (SELECT count(*) FROM period WHERE nct_id = 'NCT02060006' AND NOT is_completed)
    UNION ALL
    SELECT 'monthly rule: example NCT00904254 (status Unknown, start after the last update) left out',
           0, (SELECT count(*) FROM period WHERE nct_id = 'NCT00904254')
    UNION ALL
    SELECT 'monthly rule: passed estimates of ongoing trials not marked Overdue', 0,
           (SELECT count(*) FROM period WHERE is_ongoing
              AND ((completion_date_type = 'ESTIMATED' AND completion_date < snapshot_date
                    AND end_type <> 'Overdue')
                OR (primary_completion_date_type = 'ESTIMATED' AND primary_completion_date < snapshot_date
                    AND treatment_end_type <> 'Overdue')))
    UNION ALL
    SELECT 'monthly rule: Overdue used for trials that are not ongoing', 0,
           (SELECT count(*) FROM period WHERE NOT is_ongoing
              AND 'Overdue' IN (end_type, treatment_end_type))
    UNION ALL
    SELECT 'monthly rule: periods in the wrong order', 0,
           (SELECT count(*) FROM period
            WHERE treatment_end_month < start_month OR end_month < treatment_end_month)
    UNION ALL
    SELECT 'monthly rule: example NCT02932007 (recruiting, completion estimated 2020) active in the last month',
           1, (SELECT count(*) FROM period WHERE nct_id = 'NCT02932007'
                 AND end_month = last_month AND end_type = 'Overdue' AND NOT is_completed)

    -- fact_monthly_activity against the rules computed again from clean.trial
    UNION ALL
    SELECT 'monthly: trials started (trial x country)',
           (SELECT count(*) FROM eligible), (SELECT sum(trials_started) FROM dw.fact_monthly_activity)
    UNION ALL
    SELECT 'monthly: trials completed (trial x country)',
           (SELECT count(*) FROM eligible, cap WHERE completion_month <= last_month),
           (SELECT sum(trials_completed) FROM dw.fact_monthly_activity)
    UNION ALL
    SELECT 'monthly: active trials in ' || to_char(m, 'YYYY-MM') || ' (trial x country)',
           (SELECT count(*) FROM eligible WHERE start_month <= m AND last_active_month >= m),
           (SELECT sum(active_trials) FROM dw.fact_monthly_activity
            WHERE month_key = clean.date_key((m + interval '1 month - 1 day')::date))
    FROM unnest(ARRAY[DATE '2012-06-01', DATE '2018-01-01', DATE '2022-03-01', DATE '2026-10-01']) AS m
    UNION ALL
    SELECT 'monthly: activity statuses with a different count (2018-01, 2026-10)', 0,
           (SELECT count(*) FROM status_by_month WHERE expected <> actual)
    UNION ALL
    SELECT 'monthly: more completions than starts', 0,
           (SELECT CASE WHEN sum(trials_completed) > sum(trials_started) THEN 1 ELSE 0 END
            FROM dw.fact_monthly_activity)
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
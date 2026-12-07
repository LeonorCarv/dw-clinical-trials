-- =============================================================================
-- 13_participants.sql
-- Question:   how many participants do the trials enrol, by phase and by
--             start year, with and without the very large trials?
-- Use:        size the recruitment effort of each phase, and show how much a
--             few mass trials weigh on sums and averages of participants
-- Source:     dw.fact_trial, dim_phase, dim_trial_status (enrollment_size);
--             dw.agg_trials_year (participants_actual_large), dim_year
-- Techniques: FILTER, GROUP BY ROLLUP, PERCENTILE_CONT (median, a
--             non-additive statistic), sums kept apart in the aggregate
--
--   - Only actual participants (enrollment type Actual) are used; anticipated
--     participants are a plan, not a count.
--   - 105 trials have more than 100,000 participants (mass vaccination, mass
--     drug administration, behavioural nudges). They are real but extreme,
--     so every sum and average is shown with and without them
--     (dim_trial_status.is_large_enrollment).
--   - The median cannot be computed from the aggregate table: it is not
--     additive, so it needs the detailed fact table.
-- =============================================================================

-- 1) Actual participants by phase stage (phase 1/2 counted as phase 2,
--    phase 2/3 as phase 3).
SELECT
    CASE WHEN GROUPING(p.phase_stage) = 1 THEN 'All phases'
         ELSE p.phase_stage END                                  AS phase_stage,
    COUNT(*)                                                     AS trials_with_actual_participants,
    COUNT(*) FILTER (WHERE st.is_large_enrollment)               AS very_large_trials,
    SUM(f.participants_actual)                                   AS participants_all,
    SUM(f.participants_actual) FILTER (WHERE NOT st.is_large_enrollment)
                                                                 AS participants_without_very_large,
    ROUND(100.0 * SUM(f.participants_actual) FILTER (WHERE st.is_large_enrollment)
          / NULLIF(SUM(f.participants_actual), 0), 1)            AS pct_in_very_large_trials,
    ROUND(AVG(f.participants_actual), 1)                         AS avg_participants_all,
    ROUND(AVG(f.participants_actual) FILTER (WHERE NOT st.is_large_enrollment), 1)
                                                                 AS avg_participants_without_very_large,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.participants_actual)
                                                                 AS median_participants
FROM dw.fact_trial AS f
JOIN dw.dim_phase AS p
    ON p.phase_key = f.phase_key
JOIN dw.dim_trial_status AS st
    ON st.status_key = f.status_key
WHERE f.participants_actual IS NOT NULL
GROUP BY ROLLUP (p.phase_stage)
ORDER BY GROUPING(p.phase_stage), MIN(p.phase_order);


-- 2) Actual participants by start year, from the aggregate table. The
--    _large columns keep the very large trials apart, so the series can be
--    read with and without them.
SELECT
    y.year                                                        AS start_year,
    SUM(a.n_trials)                                               AS n_trials,
    SUM(a.n_large_enrollment)                                     AS very_large_trials,
    SUM(a.participants_actual)                                    AS participants_all,
    SUM(a.participants_actual) - SUM(a.participants_actual_large) AS participants_without_very_large,
    ROUND(100.0 * SUM(a.participants_actual_large)
          / NULLIF(SUM(a.participants_actual), 0), 1)             AS pct_in_very_large_trials
FROM dw.agg_trials_year AS a
JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key
WHERE y.year BETWEEN 2012 AND 2024
GROUP BY y.year
ORDER BY y.year;


-- Check: the totals with and without the very large trials must be the
-- same in fact_trial and agg_trials_year.
WITH detail AS (
    SELECT
        SUM(f.participants_actual) AS participants_fact,
        SUM(f.participants_actual) FILTER (WHERE NOT st.is_large_enrollment)
                                   AS participants_without_large_fact
    FROM dw.fact_trial AS f
    JOIN dw.dim_trial_status AS st ON st.status_key = f.status_key
),
aggregate AS (
    SELECT
        SUM(participants_actual) AS participants_agg,
        SUM(participants_actual) - SUM(participants_actual_large)
                                 AS participants_without_large_agg
    FROM dw.agg_trials_year
)
SELECT
    d.participants_fact,
    a.participants_agg,
    d.participants_fact = a.participants_agg AS total_ok,
    d.participants_without_large_fact,
    a.participants_without_large_agg,
    d.participants_without_large_fact = a.participants_without_large_agg AS without_large_ok
FROM detail AS d
CROSS JOIN aggregate AS a;
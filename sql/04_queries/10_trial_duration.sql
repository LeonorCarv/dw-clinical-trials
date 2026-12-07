-- =============================================================================
-- 10_trial_duration.sql
-- Question:   how long do trials last on average, by phase and sector?
-- Use:        compare the observed duration of groups of trials, to help
--             plan resources and follow clinical research
-- Source:     dw.agg_trials_year and conformed dimensions
-- Techniques: GROUPING SETS, GROUPING, SUM, NULLIF, correctly weighted average
--
--   - Start years 2012 to 2021, to reduce the weight of recent trials.
--   - Duration = start to final completion, in approximate months
--     (days / 30.4375).
--   - There is a duration only when both dates are ACTUAL (and the trial was
--     not WITHDRAWN). This includes trials with statuses other than
--     COMPLETED when their dates are actual; do not confuse it with
--     n_completed.
--   - Average = sum of durations / number of trials with a known duration;
--     NEVER the simple average of the averages of the groups.
--   - Comparisons between sectors and phases are descriptive, not causal;
--     missing durations and different kinds of trials can bias them.
-- =============================================================================

SELECT
    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'All phases'
        ELSE p.phase
    END AS phase,
    CASE
        WHEN GROUPING(s.sector) = 1 THEN 'All sectors'
        ELSE s.sector
    END AS sponsor_sector,
    SUM(a.n_trials)::bigint        AS total_trials,
    SUM(a.n_with_duration)::bigint AS trials_with_duration,
    ROUND(
        100.0 * SUM(a.n_with_duration) / NULLIF(SUM(a.n_trials), 0),
        1
    ) AS pct_with_duration,
    ROUND(
        SUM(a.sum_duration_months) / NULLIF(SUM(a.n_with_duration), 0),
        1
    ) AS avg_duration_months,
    CASE
        WHEN GROUPING(p.phase) = 1 AND GROUPING(s.sector) = 1
            THEN 'GRAND TOTAL'
        WHEN GROUPING(p.phase) = 1
            THEN 'SECTOR TOTAL'
        WHEN GROUPING(s.sector) = 1
            THEN 'PHASE TOTAL'
        ELSE 'PHASE AND SECTOR'
    END AS row_type
FROM dw.agg_trials_year AS a
JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
JOIN dw.dim_sponsor_type AS s
    ON s.sponsor_type_key = a.sponsor_type_key
WHERE y.year BETWEEN 2012 AND 2021
GROUP BY GROUPING SETS (
    (p.phase, s.sector),
    (p.phase),
    (s.sector),
    ()
)
HAVING SUM(a.n_with_duration) > 0
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;


-- Check: sums and counts in the aggregate table must equal the values
-- computed from fact_trial for 2012-2021.
WITH aggregate AS (
    SELECT
        SUM(a.sum_duration_months)     AS sum_duration_agg,
        SUM(a.n_with_duration)::bigint AS with_duration_agg
    FROM dw.agg_trials_year a
    JOIN dw.dim_year y ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2021
),
detail AS (
    SELECT
        SUM(f.duration_months)           AS sum_duration_fact,
        COUNT(f.duration_months)::bigint AS with_duration_fact
    FROM dw.fact_trial f
    JOIN dw.dim_date d ON d.date_key = f.start_date_key
    WHERE d.year BETWEEN 2012 AND 2021
)
SELECT
    a.with_duration_agg,
    d.with_duration_fact,
    a.with_duration_agg = d.with_duration_fact AS count_ok,
    a.sum_duration_agg,
    d.sum_duration_fact,
    a.sum_duration_agg IS NOT DISTINCT FROM d.sum_duration_fact AS sum_ok,
    ROUND(a.sum_duration_agg / NULLIF(a.with_duration_agg, 0), 1)
        AS overall_avg_months
FROM aggregate a
CROSS JOIN detail d;
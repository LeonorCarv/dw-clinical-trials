-- =============================================================================
-- 09_results_reporting.sql
-- Question:   among completed trials, what share has results posted on
--             ClinicalTrials.gov, by phase and sponsor sector?
-- Use:        follow the reporting of results and find differences between
--             groups that deserve a closer look
-- Source:     dw.agg_trials_year and conformed dimensions
-- Techniques: GROUPING SETS, GROUPING, SUM, rate with the right denominator
--
--   - Denominator: trials with status 'COMPLETED' in the snapshot.
--   - Numerator: those of them with has_results = 1.
--   - Results are the ones posted on ClinicalTrials.gov, not necessarily
--     published papers.
--   - Start years 2012 to 2021 only, to reduce the effect of very recent
--     trials; follow-up times and reporting duties still differ, so the
--     comparison is not causal.
--   - Each rate is sum of numerators / sum of denominators, never the simple
--     average of the rates of the groups.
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
    SUM(a.n_completed)::bigint              AS completed_trials,
    SUM(a.n_completed_with_results)::bigint AS completed_with_results,
    ROUND(
        100.0 * SUM(a.n_completed_with_results)
        / NULLIF(SUM(a.n_completed), 0),
        1
    ) AS pct_with_results,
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
    (p.phase, s.sector), -- phase and sector
    (p.phase),           -- total of each phase
    (s.sector),          -- total of each sector
    ()                   -- grand total
)
HAVING SUM(a.n_completed) > 0
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;


-- Check: the two totals of the yearly aggregate against counts made directly
-- on the detailed fact table, for 2012-2021.
WITH aggregate AS (
    SELECT
        SUM(a.n_completed)::bigint              AS completed_agg,
        SUM(a.n_completed_with_results)::bigint AS results_agg
    FROM dw.agg_trials_year AS a
    JOIN dw.dim_year AS y ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2021
),
detail AS (
    SELECT
        COUNT(*) FILTER (
            WHERE st.status_code = 'COMPLETED'
        )::bigint AS completed_fact,
        COUNT(*) FILTER (
            WHERE st.status_code = 'COMPLETED' AND f.has_results = 1
        )::bigint AS results_fact
    FROM dw.fact_trial AS f
    JOIN dw.dim_date AS d ON d.date_key = f.start_date_key
    JOIN dw.dim_trial_status AS st ON st.status_key = f.status_key
    WHERE d.year BETWEEN 2012 AND 2021
)
SELECT
    a.completed_agg,
    d.completed_fact,
    a.completed_agg = d.completed_fact AS completed_ok,
    a.results_agg,
    d.results_fact,
    a.results_agg = d.results_fact     AS results_ok
FROM aggregate AS a
CROSS JOIN detail AS d;
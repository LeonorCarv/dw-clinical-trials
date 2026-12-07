-- =============================================================================
-- 03_trials_by_year_phase.sql
-- Question:   how did the number of trials started change by year and phase?
-- Source:     dw.agg_trials_year, dim_year, dim_phase
-- Measure:    SUM(n_trials); each trial has a single phase
-- Techniques: JOIN, GROUP BY ROLLUP, GROUPING, SUM
--
-- 'Not applicable' and 'Unknown' are kept, so that no trial is left out of
-- the totals.
-- =============================================================================

SELECT
    CASE
        WHEN GROUPING(y.year) = 1 THEN 'All years'
        ELSE y.year::text
    END AS start_year,

    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'All phases'
        ELSE p.phase
    END AS phase,

    SUM(a.n_trials) AS n_trials,

    CASE
        WHEN GROUPING(y.year) = 1  THEN 'GRAND TOTAL'
        WHEN GROUPING(p.phase) = 1 THEN 'YEAR TOTAL'
        ELSE 'YEAR AND PHASE'
    END AS row_type

FROM dw.agg_trials_year AS a

JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key

JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key

WHERE y.year BETWEEN 2012 AND 2024

GROUP BY ROLLUP (y.year, p.phase)

ORDER BY
    GROUPING(y.year),
    y.year NULLS LAST,
    GROUPING(p.phase),
    MIN(p.phase_order);


-- Check: the grand total must be 118,940
SELECT SUM(n_trials) AS expected_total_trials
FROM dw.agg_trials_year;
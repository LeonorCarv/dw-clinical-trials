-- =============================================================================
-- 04_phase_sponsor_analysis.sql
-- Question:   how are the trials distributed by phase and sponsor sector?
-- Use:        compare the activity of industry, government and academia
-- Source:     dw.agg_trials_year, dim_phase, dim_sponsor_type
-- Techniques: GROUP BY CUBE, GROUPING, SUM, JOIN
--
-- The sector is the sector of the LEAD sponsor. Each trial has one phase and
-- one lead sponsor type, so the totals do not count any trial twice.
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
    SUM(a.n_trials) AS n_trials,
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
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
JOIN dw.dim_sponsor_type AS s
    ON s.sponsor_type_key = a.sponsor_type_key
GROUP BY CUBE (p.phase, s.sector)
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;


-- Check: the 'GRAND TOTAL' row must show 118,940 trials
SELECT SUM(n_trials) AS expected_total_trials
FROM dw.agg_trials_year;
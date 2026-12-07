-- =============================================================================
-- 01_scope_by_area.sql (exploratory)
-- Question: how many trials are there in each therapeutic area?
-- Source:   staging.scope_trial_area (AACT extract, 2026-11-22)
--
-- A trial can belong to more than one area, so the sum of the counts by area
-- is larger than the number of distinct trials.
-- Runs on the local database 'aact', without the AACT source schema ctgov.
-- =============================================================================

SELECT
    sta.area                   AS therapeutic_area,
    COUNT(DISTINCT sta.nct_id) AS n_trials
FROM staging.scope_trial_area AS sta
JOIN staging.scope_trials AS st
    ON st.nct_id = sta.nct_id
GROUP BY sta.area
ORDER BY n_trials DESC, sta.area;

-- Check: all 118,940 trials in scope have at least one area. There are
-- 132,980 trial-area pairs, more than the number of distinct trials.
SELECT
    (SELECT COUNT(*) FROM staging.scope_trials) AS trials_in_scope,
    COUNT(DISTINCT sta.nct_id)                  AS trials_with_area,
    COUNT(*)                                    AS trial_area_pairs,
    COUNT(DISTINCT sta.area)                    AS distinct_areas,
    COUNT(DISTINCT sta.nct_id) =
        (SELECT COUNT(*) FROM staging.scope_trials) AS coverage_ok
FROM staging.scope_trial_area AS sta;
-- =============================================================================
-- 02_scope_volumes.sql (exploratory)
-- Question: how much data was extracted and loaded?
-- Source:   staging (AACT extract, 2026-11-22)
--
-- Every staging table already holds only the trials in scope.
-- Runs on the local database 'aact', without the AACT source schema ctgov.
--
--   * 'site_counts (trial-country rows)' counts rows, not sites
--   * 'sites (sum of n_sites)' counts the sites with SUM(n_sites)
--   * 'trials with results' counts trials with were_results_reported = true
--   * a trial can have several conditions, interventions and sponsors
--   * 'ord' only keeps the rows in this order (UNION ALL does not)
-- =============================================================================

SELECT record_type, n
FROM (
    SELECT 1 AS ord, 'scope_trials' AS record_type, COUNT(*) AS n
    FROM staging.scope_trials
    UNION ALL
    SELECT 2, 'trials in more than one area', COUNT(*)
    FROM (
        SELECT nct_id
        FROM staging.scope_trial_area
        GROUP BY nct_id
        HAVING COUNT(DISTINCT area) > 1
    ) AS multi_area
    UNION ALL
    SELECT 3, 'scope_trial_area (trial-area pairs)', COUNT(*)
    FROM staging.scope_trial_area
    UNION ALL
    SELECT 4, 'trials', COUNT(*)
    FROM staging.trials
    UNION ALL
    SELECT 5, 'sponsors', COUNT(*)
    FROM staging.sponsors
    UNION ALL
    SELECT 6, 'conditions', COUNT(*)
    FROM staging.conditions
    UNION ALL
    SELECT 7, 'interventions', COUNT(*)
    FROM staging.interventions
    UNION ALL
    SELECT 8, 'countries (trial-country rows)', COUNT(*)
    FROM staging.countries
    UNION ALL
    SELECT 9, 'site_counts (trial-country rows)', COUNT(*)
    FROM staging.site_counts
    UNION ALL
    SELECT 10, 'sites (sum of n_sites)', COALESCE(SUM(n_sites), 0)::bigint
    FROM staging.site_counts
    UNION ALL
    SELECT 11, 'adverse_events', COUNT(*)
    FROM staging.adverse_events
    UNION ALL
    SELECT 12, 'result_groups', COUNT(*)
    FROM staging.result_groups
    UNION ALL
    SELECT 13, 'trials with results', COUNT(*)
    FROM staging.trials
    WHERE were_results_reported IS TRUE
) AS volumes
ORDER BY ord;
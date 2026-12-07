-- =============================================================================
-- 10_check_dimensions.sql
-- Checks the dimensions and bridges. Every row should show ok = true.
-- =============================================================================

WITH n AS (SELECT count(*) AS trials FROM clean.trial),
checks (check_name, expected, actual) AS (
    -- Date dimension
    SELECT 'dim_date: one row per day, no gaps',
           (SELECT max(full_date) - min(full_date) + 1 FROM dw.dim_date),
           (SELECT count(*) FROM dw.dim_date WHERE date_key <> 0)
    UNION ALL
    SELECT 'dim_date: every trial date is in the dimension', 0,
           (SELECT count(*) FROM clean.trial t, unnest(ARRAY[
                t.study_first_submitted_date, t.start_date, t.primary_completion_date,
                t.completion_date, t.results_first_posted_date]) AS d
            WHERE d IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM dw.dim_date x WHERE x.full_date = d))
    UNION ALL
    SELECT 'dim_month: one row per month',
           (SELECT count(DISTINCT year_month) FROM dw.dim_date WHERE date_key <> 0),
           (SELECT count(*) FROM dw.dim_month)

    -- Every trial gets exactly one key in each dimension used by fact_trial
    UNION ALL SELECT 'key: area group',           trials, (SELECT count(*) FROM clean.key_area_group)           FROM n
    UNION ALL SELECT 'key: trial status',         trials, (SELECT count(*) FROM clean.key_trial_status)         FROM n
    UNION ALL SELECT 'key: design',               trials, (SELECT count(*) FROM clean.key_design)               FROM n
    UNION ALL SELECT 'key: population',           trials, (SELECT count(*) FROM clean.key_population)           FROM n
    UNION ALL SELECT 'key: intervention profile', trials, (SELECT count(*) FROM clean.key_intervention_profile) FROM n
    UNION ALL SELECT 'key: country group',        trials, (SELECT count(*) FROM clean.key_country_group)        FROM n
    UNION ALL SELECT 'key: condition group',      trials, (SELECT count(*) FROM clean.key_condition_group)      FROM n
    UNION ALL SELECT 'key: audit',                trials, (SELECT count(*) FROM clean.key_audit)                FROM n
    UNION ALL
    SELECT 'key: lead sponsor', trials,
           (SELECT count(*) FROM clean.trial t JOIN dw.dim_sponsor s
                ON s.sponsor_name = t.lead_sponsor_name AND s.agency_class = t.lead_agency_class)
    FROM n
    UNION ALL
    SELECT 'key: phase', trials,
           (SELECT count(*) FROM clean.trial t JOIN dw.dim_phase p ON p.phase_code = t.phase)
    FROM n
    UNION ALL
    SELECT 'dim_trial_status: trials with more than 100,000 participants',
           (SELECT count(*) FROM clean.trial WHERE is_large_enrollment),
           (SELECT count(*) FROM clean.key_trial_status k
            JOIN dw.dim_trial_status s USING (status_key) WHERE s.is_large_enrollment)
    UNION ALL
    SELECT 'dim_country: every country has a region and income group', 0,
           (SELECT count(*) FROM dw.dim_country WHERE region = 'Not classified')
    UNION ALL
    SELECT 'key: sponsor type of every sponsor',
           (SELECT count(*) FROM dw.dim_sponsor),
           (SELECT count(*) FROM dw.dim_sponsor s JOIN dw.dim_sponsor_type t USING (sponsor_type_key))

    -- Bridges: weights sum to 1 in every group ...
    UNION ALL
    SELECT 'bridge_area_group: weights sum to 1', 0,
           (SELECT count(*) FROM (SELECT area_group_key FROM dw.bridge_area_group
                                  GROUP BY 1 HAVING abs(sum(weight) - 1) > 1e-9) x)
    UNION ALL
    SELECT 'bridge_country_group: weights sum to 1', 0,
           (SELECT count(*) FROM (SELECT country_group_key FROM dw.bridge_country_group
                                  GROUP BY 1 HAVING abs(sum(weight) - 1) > 1e-9) x)
    UNION ALL
    SELECT 'bridge_condition_group: weights sum to 1', 0,
           (SELECT count(*) FROM (SELECT condition_group_key FROM dw.bridge_condition_group
                                  GROUP BY 1 HAVING abs(sum(weight) - 1) > 1e-9) x)

    -- ... so a weighted count of trials gives the real number of trials
    UNION ALL
    SELECT 'weighted trials by area = trials', trials,
           (SELECT round(sum(b.weight)) FROM clean.key_area_group k
            JOIN dw.bridge_area_group b USING (area_group_key))
    FROM n
    UNION ALL
    SELECT 'weighted trials by country = trials', trials,
           (SELECT round(sum(b.weight)) FROM clean.key_country_group k
            JOIN dw.bridge_country_group b USING (country_group_key))
    FROM n
    UNION ALL
    SELECT 'weighted trials by condition = trials', trials,
           (SELECT round(sum(b.weight)) FROM clean.key_condition_group k
            JOIN dw.bridge_condition_group b USING (condition_group_key))
    FROM n

    -- Bridges rebuild the original trial-country and trial-condition pairs
    UNION ALL
    SELECT 'country bridge rebuilds trial x country pairs',
           (SELECT count(*) FROM clean.trial_country),
           (SELECT count(*) FROM clean.key_country_group k
            JOIN dw.bridge_country_group b USING (country_group_key))
    UNION ALL
    SELECT 'condition bridge rebuilds trial x condition pairs',
           (SELECT count(*) FROM clean.trial_condition),
           (SELECT count(*) FROM clean.key_condition_group k
            JOIN dw.bridge_condition_group b USING (condition_group_key))
    UNION ALL
    SELECT 'area bridge rebuilds trial x area pairs',
           (SELECT count(*) FROM clean.trial_area),
           (SELECT count(*) FROM clean.key_area_group k
            JOIN dw.bridge_area_group b USING (area_group_key))
)
SELECT check_name, expected, actual, expected = actual AS ok
FROM checks;

-- Size of each dimension and bridge
SELECT 'dim_date' AS table_name, count(*) AS n_rows FROM dw.dim_date
UNION ALL SELECT 'dim_therapeutic_area',     count(*) FROM dw.dim_therapeutic_area
UNION ALL SELECT 'bridge_area_group',        count(*) FROM dw.bridge_area_group
UNION ALL SELECT 'dim_area',                 count(*) FROM dw.dim_area
UNION ALL SELECT 'dim_phase',                count(*) FROM dw.dim_phase
UNION ALL SELECT 'dim_sponsor_type',         count(*) FROM dw.dim_sponsor_type
UNION ALL SELECT 'dim_sponsor',              count(*) FROM dw.dim_sponsor
UNION ALL SELECT 'dim_audit',                count(*) FROM dw.dim_audit
UNION ALL SELECT 'dim_country',              count(*) FROM dw.dim_country
UNION ALL SELECT 'bridge_country_group',     count(*) FROM dw.bridge_country_group
UNION ALL SELECT 'country groups',           count(DISTINCT country_group_key) FROM dw.bridge_country_group
UNION ALL SELECT 'dim_condition',            count(*) FROM dw.dim_condition
UNION ALL SELECT 'bridge_condition_group',   count(*) FROM dw.bridge_condition_group
UNION ALL SELECT 'condition groups',         count(DISTINCT condition_group_key) FROM dw.bridge_condition_group
UNION ALL SELECT 'dim_trial_status',         count(*) FROM dw.dim_trial_status
UNION ALL SELECT 'dim_design',               count(*) FROM dw.dim_design
UNION ALL SELECT 'dim_population',           count(*) FROM dw.dim_population
UNION ALL SELECT 'dim_intervention_profile', count(*) FROM dw.dim_intervention_profile
UNION ALL SELECT 'dim_activity_status',      count(*) FROM dw.dim_activity_status;
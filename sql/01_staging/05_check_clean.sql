-- =============================================================================
-- 05_check_clean.sql
-- Checks the result of 04_clean.sql. Every row should show ok = true.
-- =============================================================================

WITH checks (check_name, expected, actual) AS (
    -- Completeness: one row per trial, nothing lost
    SELECT 'trial: one row per staging trial',
           (SELECT count(*) FROM staging.trials), (SELECT count(*) FROM clean.trial)
    UNION ALL
    SELECT 'eligibility: one row per trial',
           (SELECT count(*) FROM clean.trial), (SELECT count(*) FROM clean.eligibility)
    UNION ALL
    SELECT 'design: one row per trial',
           (SELECT count(*) FROM clean.trial), (SELECT count(*) FROM clean.design)
    UNION ALL
    SELECT 'trials with a lead sponsor in clean.sponsor',
           (SELECT count(*) FROM clean.trial),
           (SELECT count(*) FROM clean.trial t JOIN clean.sponsor s
                ON s.sponsor_name = t.lead_sponsor_name AND s.agency_class = t.lead_agency_class)
    UNION ALL
    SELECT 'trials with at least one country row',
           (SELECT count(*) FROM clean.trial), (SELECT count(DISTINCT nct_id) FROM clean.trial_country)
    UNION ALL
    SELECT 'trials with at least one condition',
           (SELECT count(*) FROM clean.trial), (SELECT count(DISTINCT nct_id) FROM clean.trial_condition)
    UNION ALL
    SELECT 'trials with at least one therapeutic area',
           (SELECT count(*) FROM clean.trial), (SELECT count(DISTINCT nct_id) FROM clean.trial_area)
    UNION ALL
    SELECT 'trials with at least one intervention type',
           (SELECT count(*) FROM clean.trial), (SELECT count(DISTINCT nct_id) FROM clean.trial_intervention_type)

    -- Countries: sites preserved and weights summing to 1
    UNION ALL
    SELECT 'sites: same total as staging',
           (SELECT sum(n_sites) FROM staging.site_counts), (SELECT sum(n_sites) FROM clean.trial_country)
    UNION ALL
    SELECT 'sites: country rows add up to the trial total',
           (SELECT sum(n_sites) FROM clean.trial), (SELECT sum(n_sites) FROM clean.trial_country)
    UNION ALL
    SELECT 'trials whose site shares do not sum to 1',
           0, (SELECT count(*) FROM (SELECT nct_id FROM clean.trial_country GROUP BY nct_id
                                     HAVING abs(sum(site_share) - 1) > 1e-9) x)

    -- Dates
    UNION ALL
    SELECT 'end date before start date',
           0, (SELECT count(*) FROM clean.trial
               WHERE completion_date < start_date OR primary_completion_date < start_date)
    UNION ALL
    SELECT 'primary completion after completion',
           0, (SELECT count(*) FROM clean.trial WHERE primary_completion_date > completion_date)
    UNION ALL
    SELECT 'placeholder dates (2090 or later)',
           0, (SELECT count(*) FROM clean.trial
               WHERE greatest(completion_date, primary_completion_date) >= DATE '2090-01-01')
    UNION ALL
    SELECT 'dates without a type (actual / estimated)',
           0, (SELECT count(*) FROM clean.trial
               WHERE (start_date IS NOT NULL AND start_date_type IS NULL)
                  OR (primary_completion_date IS NOT NULL AND primary_completion_date_type IS NULL)
                  OR (completion_date IS NOT NULL AND completion_date_type IS NULL))
    UNION ALL
    SELECT 'actual dates after the AACT snapshot',
           0, (SELECT count(*) FROM clean.trial
               WHERE (start_date_type = 'ACTUAL' AND start_date > DATE '2026-11-22')
                  OR (completion_date_type = 'ACTUAL' AND completion_date > DATE '2026-11-22'))
    UNION ALL
    SELECT 'status Unknown: imputed actual dates after the month of the last update',
           0, (SELECT count(*) FROM clean.dq_issue d JOIN clean.trial t USING (nct_id)
               WHERE d.rule = 'type_imputed' AND d.new_value = 'ACTUAL' AND t.overall_status = 'UNKNOWN'
                 AND date_trunc('month', CASE d.column_name WHEN 'start_date_type' THEN t.start_date
                                                            WHEN 'primary_completion_date_type' THEN t.primary_completion_date
                                                            WHEN 'completion_date_type' THEN t.completion_date END)
                     > date_trunc('month', t.last_update_submitted_date))
    UNION ALL
    SELECT 'negative durations or times to results',
           0, (SELECT count(*) FROM clean.trial WHERE duration_months < 0 OR months_to_results < 0)

    -- Participants
    UNION ALL
    SELECT 'enrollment equals actual + anticipated',
           (SELECT count(*) FROM clean.trial WHERE enrollment IS NOT NULL),
           (SELECT count(*) FROM clean.trial
            WHERE enrollment = coalesce(participants_actual, 0) + coalesce(participants_anticipated, 0)
              AND (participants_actual IS NULL OR participants_anticipated IS NULL))
    UNION ALL
    SELECT 'enrollment above 10,000,000',
           0, (SELECT count(*) FROM clean.trial WHERE enrollment > 10000000)

    -- Codes standardised
    UNION ALL
    SELECT 'missing phase / allocation / masking codes',
           0, (SELECT count(*) FROM clean.trial WHERE phase IS NULL)
            + (SELECT count(*) FROM clean.design WHERE allocation IS NULL OR masking IS NULL
                                                    OR intervention_model IS NULL OR primary_purpose IS NULL)

    -- Ages
    UNION ALL
    SELECT 'ages that could not be converted',
           0, (SELECT count(*) FROM staging.eligibilities s JOIN clean.eligibility c USING (nct_id)
               WHERE (nullif(s.minimum_age, '') IS NOT NULL AND c.min_age_years IS NULL)
                  OR (nullif(s.maximum_age, '') IS NOT NULL AND c.max_age_years IS NULL
                      AND clean.age_in_years(s.maximum_age) < 120))
    UNION ALL
    SELECT 'minimum age above maximum age',
           0, (SELECT count(*) FROM clean.eligibility WHERE min_age_years > max_age_years)
)
SELECT check_name, expected, actual, expected = actual AS ok
FROM checks;

-- Information (no expected value)
SELECT 'trials with more than 100,000 participants' AS info, count(*) AS n
FROM clean.trial WHERE is_large_enrollment
UNION ALL
SELECT 'condition rows with an unclassified MeSH term', count(*)
FROM clean.trial_condition tc JOIN clean.mesh_term_category m USING (mesh_term)
WHERE m.category_code = 'UNCLASSIFIED'
UNION ALL
SELECT 'distinct lead sponsor names', count(*) FROM clean.sponsor
UNION ALL
SELECT 'distinct sponsor groups', count(DISTINCT sponsor_group) FROM clean.sponsor;

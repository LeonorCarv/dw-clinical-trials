-- =============================================================================
-- 14_final_rule.sql
-- Question:   did results reporting change after the US Final Rule
--             (42 CFR Part 11, in force since 18 January 2017)?
-- Use:        compare the share of completed trials with results posted,
--             and how fast they were posted, before and after the rule
-- Source:     dw.fact_trial, dim_primary_completion_date (role-playing view
--             of dim_date, attribute final_rule_period), dim_trial_status,
--             dim_sponsor, dim_phase, bridge_country_group, dim_country
-- Techniques: role-playing dimension, GROUP BY ROLLUP, FILTER,
--             PERCENTILE_CONT, EXISTS through a bridge table
--
--   - The rule applies by primary completion date, so the period comes from
--     the primary completion date (actual dates only).
--   - Two windows of four years each: 18 Jan 2013 to 17 Jan 2017 (before)
--     and 18 Jan 2017 to 17 Jan 2021 (after). Every trial in the second
--     window had more than five years to post results by the snapshot
--     (22 Nov 2026), well beyond the 12-month deadline.
--   - Only completed trials, and no phase 1 trials (the rule does not cover
--     them).
--   - 'pct_within_12_months' counts results submitted at most 12 months
--     after the primary completion (months_to_results <= 12).
--   - Limitation: the project keeps only trials started from 2012 on, so the
--     'before' window holds shorter trials than the 'after' window. The
--     comparison is descriptive and does not prove an effect of the rule.
-- =============================================================================

-- 1) All trials, by period and sponsor sector.
SELECT
    CASE WHEN GROUPING(pc.primary_completion_final_rule_period) = 1 THEN 'Both periods'
         ELSE pc.primary_completion_final_rule_period END          AS period,
    CASE WHEN GROUPING(s.sector) = 1 THEN 'All sectors'
         ELSE s.sector END                                         AS sponsor_sector,
    COUNT(*)                                                       AS completed_trials,
    SUM(f.has_results)                                             AS with_results,
    ROUND(100.0 * SUM(f.has_results) / COUNT(*), 1)                AS pct_with_results,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.months_to_results <= 12) / COUNT(*), 1)
                                                                   AS pct_within_12_months,
    ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.months_to_results)::numeric, 1)
                                                                   AS median_months_to_results
FROM dw.fact_trial AS f
JOIN dw.dim_primary_completion_date AS pc
    ON pc.primary_completion_date_key = f.primary_completion_date_key
JOIN dw.dim_trial_status AS st
    ON st.status_key = f.status_key
JOIN dw.dim_sponsor AS s
    ON s.sponsor_key = f.sponsor_key
JOIN dw.dim_phase AS p
    ON p.phase_key = f.phase_key
WHERE st.status_code = 'COMPLETED'
  AND st.primary_completion_date_type = 'Actual'
  AND p.phase_code NOT IN ('EARLY_PHASE1', 'PHASE1')
  AND s.sector <> 'Unknown'
  AND pc.primary_completion_date BETWEEN DATE '2013-01-18' AND DATE '2021-01-17'
GROUP BY ROLLUP (pc.primary_completion_final_rule_period, s.sector)
ORDER BY GROUPING(pc.primary_completion_final_rule_period),
         pc.primary_completion_final_rule_period DESC,  -- 'Before' first
         GROUPING(s.sector),
         s.sector;


-- 2) The same comparison for trials with at least one site in the United
--    States, where the rule applies to most drug and device trials.
SELECT
    CASE WHEN GROUPING(pc.primary_completion_final_rule_period) = 1 THEN 'Both periods'
         ELSE pc.primary_completion_final_rule_period END          AS period,
    COUNT(*)                                                       AS completed_trials,
    SUM(f.has_results)                                             AS with_results,
    ROUND(100.0 * SUM(f.has_results) / COUNT(*), 1)                AS pct_with_results,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.months_to_results <= 12) / COUNT(*), 1)
                                                                   AS pct_within_12_months,
    ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.months_to_results)::numeric, 1)
                                                                   AS median_months_to_results
FROM dw.fact_trial AS f
JOIN dw.dim_primary_completion_date AS pc
    ON pc.primary_completion_date_key = f.primary_completion_date_key
JOIN dw.dim_trial_status AS st
    ON st.status_key = f.status_key
JOIN dw.dim_sponsor AS s
    ON s.sponsor_key = f.sponsor_key
JOIN dw.dim_phase AS p
    ON p.phase_key = f.phase_key
WHERE st.status_code = 'COMPLETED'
  AND st.primary_completion_date_type = 'Actual'
  AND p.phase_code NOT IN ('EARLY_PHASE1', 'PHASE1')
  AND s.sector <> 'Unknown'
  AND pc.primary_completion_date BETWEEN DATE '2013-01-18' AND DATE '2021-01-17'
  AND EXISTS (SELECT 1
              FROM dw.bridge_country_group AS b
              JOIN dw.dim_country AS c ON c.country_key = b.country_key
              WHERE b.country_group_key = f.country_group_key
                AND c.country_name = 'United States')
GROUP BY ROLLUP (pc.primary_completion_final_rule_period)
ORDER BY GROUPING(pc.primary_completion_final_rule_period),
         pc.primary_completion_final_rule_period DESC;


-- Check: the trials in the two windows, counted from the role-playing view
-- and from schema clean, must be the same.
SELECT trials_dw, trials_clean, trials_dw = trials_clean AS ok
FROM (
SELECT
    (SELECT COUNT(*)
     FROM dw.fact_trial f
     JOIN dw.dim_primary_completion_date pc USING (primary_completion_date_key)
     JOIN dw.dim_trial_status st USING (status_key)
     JOIN dw.dim_phase p USING (phase_key)
     JOIN dw.dim_sponsor s USING (sponsor_key)
     WHERE st.status_code = 'COMPLETED'
       AND st.primary_completion_date_type = 'Actual'
       AND p.phase_code NOT IN ('EARLY_PHASE1', 'PHASE1')
       AND s.sector <> 'Unknown'
       AND pc.primary_completion_date BETWEEN DATE '2013-01-18' AND DATE '2021-01-17'
    ) AS trials_dw,
    (SELECT COUNT(*)
     FROM clean.trial t
     WHERE t.overall_status = 'COMPLETED'
       AND t.primary_completion_date_type = 'ACTUAL'
       AND t.phase NOT IN ('EARLY_PHASE1', 'PHASE1')
       AND t.lead_agency_class <> 'UNKNOWN'
       AND t.primary_completion_date BETWEEN DATE '2013-01-18' AND DATE '2021-01-17'
    ) AS trials_clean
) AS x;
-- =============================================================================
-- 08_geographic_distribution.sql
-- Question:   in which countries do most trials take place?
-- Use:        rank the countries with more trials in scope, and tell apart the
--             presence of a trial in a country from its weighted share
-- Source:     dw.fact_trial, bridge_country_group, dim_country
-- Techniques: GROUP BY, JOIN through a bridge table, weights, percentages
--
-- A trial can run in several countries. 'trials_with_sites' counts the same
-- trial once in each country where it has sites; do not sum it over
-- countries to get the number of distinct trials in the world.
-- The weighted share splits each trial among its countries by share of
-- sites (bridge_country_group.weight).
-- =============================================================================

WITH distribution AS (
    SELECT
        c.country_name,
        c.region,
        COUNT(*)::bigint               AS trials_with_sites,
        SUM(f.trial_count * b.weight)  AS weighted_trials
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
    JOIN dw.dim_country AS c
      ON c.country_key = b.country_key
    GROUP BY c.country_key, c.country_name, c.region
)
SELECT
    country_name,
    region,
    trials_with_sites,
    ROUND(weighted_trials, 1) AS weighted_trials,
    ROUND(
        100.0 * weighted_trials /
        NULLIF((SELECT SUM(trial_count) FROM dw.fact_trial), 0),
        1
    ) AS pct_of_weighted_total
FROM distribution
WHERE country_name <> 'Unknown' -- no country: left out of the ranking, not of the total
ORDER BY trials_with_sites DESC, country_name
LIMIT 15;


-- Check (including 'Unknown'):
-- 1) the weighted sum over all countries must be 118,940 trials;
-- 2) the number of trial-country pairs must match schema clean.
WITH totals AS (
    SELECT
        SUM(f.trial_count * b.weight) AS weighted_total,
        COUNT(*)::bigint              AS trial_country_pairs
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
),
reference AS (
    SELECT SUM(trial_count)::bigint AS total_dw FROM dw.fact_trial
)
SELECT
    ROUND(t.weighted_total, 0)                AS weighted_total,
    r.total_dw,
    ROUND(t.weighted_total, 0) = r.total_dw   AS weights_ok,
    t.trial_country_pairs,
    (SELECT COUNT(*) FROM clean.trial_country) AS pairs_clean,
    t.trial_country_pairs = (SELECT COUNT(*) FROM clean.trial_country) AS pairs_ok
FROM totals AS t
CROSS JOIN reference AS r;
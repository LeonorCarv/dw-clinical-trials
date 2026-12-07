-- =============================================================================
-- 07_top_sponsors.sql
-- Question:   which are the five largest sponsor groups in each sector?
-- Use:        find the organisations that sponsor the most trials in scope
--             (trials started between 2012 and 2024)
-- Source:     dw.fact_trial, dim_sponsor
-- Techniques: GROUP BY, ROW_NUMBER(), RANK(), PARTITION BY, percentages
--
-- sponsor_group joins the names of companies of the same group; for the
-- other sponsors the group is the sponsor's own name.
-- Only the lead sponsor of each trial is counted.
-- =============================================================================

WITH trials_by_group AS (
    SELECT
        s.sector                  AS sponsor_sector,
        s.sponsor_group           AS sponsor_group,
        SUM(f.trial_count)::bigint AS n_trials
    FROM dw.fact_trial AS f
    JOIN dw.dim_sponsor AS s
      ON s.sponsor_key = f.sponsor_key
    GROUP BY s.sector, s.sponsor_group
),
ranking AS (
    SELECT
        sponsor_sector,
        sponsor_group,
        n_trials,
        ROW_NUMBER() OVER (
            PARTITION BY sponsor_sector
            ORDER BY n_trials DESC, sponsor_group
        ) AS position,
        RANK() OVER (
            PARTITION BY sponsor_sector
            ORDER BY n_trials DESC
        ) AS position_with_ties,
        ROUND(
            100.0 * n_trials
            / NULLIF(SUM(n_trials) OVER (PARTITION BY sponsor_sector), 0),
            1
        ) AS pct_of_sector
    FROM trials_by_group
)
SELECT
    sponsor_sector,
    position,
    position_with_ties,
    sponsor_group,
    n_trials,
    pct_of_sector
FROM ranking
WHERE position <= 5
ORDER BY sponsor_sector, position;


-- Check: each trial has exactly one lead sponsor, so the sum by sponsor group
-- must match the total of fact_trial (118,940).
WITH by_group AS (
    SELECT
        s.sector,
        s.sponsor_group,
        SUM(f.trial_count)::bigint AS n_trials
    FROM dw.fact_trial f
    JOIN dw.dim_sponsor s ON s.sponsor_key = f.sponsor_key
    GROUP BY s.sector, s.sponsor_group
)
SELECT
    (SELECT SUM(n_trials) FROM by_group)      AS total_by_group,
    (SELECT SUM(trial_count) FROM dw.fact_trial) AS total_dw,
    (SELECT SUM(n_trials) FROM by_group)
      = (SELECT SUM(trial_count) FROM dw.fact_trial) AS ok;
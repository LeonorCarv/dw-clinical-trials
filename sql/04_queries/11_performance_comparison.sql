-- =============================================================================
-- 11_performance_comparison.sql
-- Question:   trials started by year and phase (2012-2024): which of the two
--             sources answers faster, fact_trial or agg_trials_year?
-- Goal:       show the use of a pre-aggregated fact table, and check that it
--             gives the same result as the detailed table
--
-- Reading EXPLAIN ANALYZE:
--   - "Execution Time": time spent running the query, in ms
--   - "Seq Scan" / "Index Scan": how the data was read
--   - "actual rows": rows that went through each step
--   - "Buffers": data pages read or found in cache
--
-- EXPLAIN ANALYZE runs the query but shows the plan and the times, NOT the
-- result table; the final check compares the values.
-- Times depend on cache, hardware and load. Run the file several times and
-- compare the median of each alternative before reporting a speed-up.
-- =============================================================================

-- A) DETAILED TABLE (118,940 trials)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    d.year  AS start_year,
    p.phase AS phase,
    SUM(f.trial_count)::bigint AS n_trials
FROM dw.fact_trial AS f
JOIN dw.dim_date AS d
    ON d.date_key = f.start_date_key
JOIN dw.dim_phase AS p
    ON p.phase_key = f.phase_key
WHERE d.year BETWEEN 2012 AND 2024
GROUP BY d.year, p.phase
ORDER BY d.year, p.phase;

-- B) SAME QUERY ON THE PRE-AGGREGATED TABLE (3,405 rows)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    y.year  AS start_year,
    p.phase AS phase,
    SUM(a.n_trials)::bigint AS n_trials
FROM dw.agg_trials_year AS a
JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
WHERE y.year BETWEEN 2012 AND 2024
GROUP BY y.year, p.phase
ORDER BY y.year, p.phase;

-- C) CHECK: the counts by year and phase must be the same.
-- The comparison is made on keys, to avoid differences in labels.
WITH detail AS (
    SELECT
        d.year AS year,
        f.phase_key,
        SUM(f.trial_count)::bigint AS n_trials
    FROM dw.fact_trial AS f
    JOIN dw.dim_date AS d
        ON d.date_key = f.start_date_key
    WHERE d.year BETWEEN 2012 AND 2024
    GROUP BY d.year, f.phase_key
),
aggregate AS (
    SELECT
        y.year AS year,
        a.phase_key,
        SUM(a.n_trials)::bigint AS n_trials
    FROM dw.agg_trials_year AS a
    JOIN dw.dim_year AS y
        ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2024
    GROUP BY y.year, a.phase_key
),
differences AS (
    SELECT
        COALESCE(d.year, a.year)           AS year,
        COALESCE(d.phase_key, a.phase_key) AS phase_key,
        d.n_trials AS n_detail,
        a.n_trials AS n_aggregate
    FROM detail AS d
    FULL OUTER JOIN aggregate AS a
        ON a.year = d.year
       AND a.phase_key = d.phase_key
    WHERE d.n_trials IS DISTINCT FROM a.n_trials
)
SELECT
    (SELECT SUM(n_trials) FROM detail)    AS total_detail,
    (SELECT SUM(n_trials) FROM aggregate) AS total_aggregate,
    (SELECT COUNT(*) FROM differences)    AS different_groups,
    (SELECT COUNT(*) FROM differences) = 0 AS same_results;
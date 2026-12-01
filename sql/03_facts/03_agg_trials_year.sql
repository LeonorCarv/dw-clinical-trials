-- =============================================================================
-- 03_agg_trials_year.sql
-- agg_trials_year: aggregate of fact_trial, one row per
--   start year x area group x sponsor type x phase.
--
-- The dimensions are shrunken: the start date becomes the start year
-- (dim_year), the sponsor becomes the sponsor type (dim_sponsor_type).
-- All measures are additive sums or counts. Averages and rates are computed
-- from them, never stored, so they stay correct at any level:
--   average sites per trial    = n_sites / n_trials
--   average duration (months)  = sum_duration_months / n_with_duration
--   average months to results  = sum_months_to_results / n_with_months_to_results
--   results reporting rate     = n_completed_with_results / n_completed
--     (e.g. before / after the US Final Rule of 2017; recent trials have had
--      less time to post results)
-- =============================================================================

DROP TABLE IF EXISTS dw.agg_trials_year CASCADE;

CREATE TABLE dw.agg_trials_year (
    start_year_key           integer  NOT NULL REFERENCES dw.dim_date,   -- 31 Dec of the year (dim_year)
    area_group_key           smallint NOT NULL REFERENCES dw.dim_therapeutic_area,
    sponsor_type_key         smallint NOT NULL REFERENCES dw.dim_sponsor_type,
    phase_key                smallint NOT NULL REFERENCES dw.dim_phase,
    audit_key                smallint NOT NULL REFERENCES dw.dim_audit,

    n_trials                 integer  NOT NULL,
    n_sites                  integer  NOT NULL,
    participants_actual      bigint,
    participants_anticipated bigint,
    n_completed              integer  NOT NULL,
    n_completed_with_results integer  NOT NULL,
    n_with_results           integer  NOT NULL,
    sum_duration_months      numeric(10,1),
    n_with_duration          integer  NOT NULL,
    sum_months_to_results    numeric(10,1),
    n_with_months_to_results integer  NOT NULL,

    PRIMARY KEY (start_year_key, area_group_key, sponsor_type_key, phase_key)
);

INSERT INTO dw.agg_trials_year
SELECT d.year * 10000 + 1231,                -- key of 31 December of the start year
       f.area_group_key,
       s.sponsor_type_key,
       f.phase_key,
       3,                                    -- audit: derived
       sum(f.trial_count),
       sum(f.n_sites),
       sum(f.participants_actual),
       sum(f.participants_anticipated),
       count(*) FILTER (WHERE st.status_code = 'COMPLETED'),
       count(*) FILTER (WHERE st.status_code = 'COMPLETED' AND f.has_results = 1),
       sum(f.has_results),
       sum(f.duration_months),
       count(f.duration_months),
       sum(f.months_to_results),
       count(f.months_to_results)
FROM dw.fact_trial f
JOIN dw.dim_date d          ON d.date_key = f.start_date_key
JOIN dw.dim_sponsor s       USING (sponsor_key)
JOIN dw.dim_trial_status st USING (status_key)
GROUP BY 1, 2, 3, 4;

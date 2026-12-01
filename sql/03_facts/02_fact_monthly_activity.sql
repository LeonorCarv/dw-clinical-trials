-- =============================================================================
-- 02_fact_monthly_activity.sql
-- fact_monthly_activity: periodic snapshot, one row per
--   month x country x area group x phase x sponsor type x activity status.
--
-- AACT keeps only the current status of each trial, so the monthly picture is
-- rebuilt from the trial dates:
--   * a trial is active from the month of its start to the month of its final
--     completion (or primary completion, if the final one is missing);
--   * in treatment up to the month of the primary completion, in follow-up
--     after it; the activity status also says whether that end date is actual,
--     estimated or missing;
--   * withdrawn and not-yet-recruiting trials are left out (they never
--     started); 9 trials without any end date count only in their start month;
--   * months go up to the last full month before the AACT snapshot
--     (October 2026).
--
-- Measures:
--   active_trials     trials active in the month. SEMI-ADDITIVE: it can be
--                     summed over area, phase, sponsor type and activity
--                     status, but NOT over months (like a bank balance: use
--                     the average or the value of one month). It is not
--                     additive over countries either, because a trial runs
--                     in several countries.
--   trials_started    trials that started in the month   (additive flow)
--   trials_completed  trials whose final completion date falls in the month
--                     (additive flow; actual or estimated, see activity status)
-- Like active_trials, the two flows count a trial once in each of its
-- countries.
-- =============================================================================

DROP TABLE IF EXISTS dw.fact_monthly_activity CASCADE;

CREATE TABLE dw.fact_monthly_activity (
    month_key           integer  NOT NULL,   -- last day of the month (dim_month)
    country_key         smallint NOT NULL,
    area_group_key      smallint NOT NULL,
    phase_key           smallint NOT NULL,
    sponsor_type_key    smallint NOT NULL,
    activity_status_key smallint NOT NULL,
    audit_key           smallint NOT NULL,

    active_trials       integer  NOT NULL,
    trials_started      integer  NOT NULL,
    trials_completed    integer  NOT NULL
);

-- About 8 million trial x month x country rows are grouped here.
SET work_mem = '256MB';

INSERT INTO dw.fact_monthly_activity
WITH trial_period AS (
    SELECT f.nct_id,
           f.area_group_key,
           f.phase_key,
           s.sponsor_type_key,
           f.country_group_key,
           date_trunc('month', t.start_date)::date AS start_month,
           date_trunc('month', coalesce(t.primary_completion_date, t.completion_date,
                                        t.start_date))::date AS treatment_end_month,
           date_trunc('month', coalesce(t.completion_date, t.primary_completion_date,
                                        t.start_date))::date AS end_month,
           date_trunc('month', t.completion_date)::date AS completion_month,
           CASE WHEN t.primary_completion_date IS NULL THEN 'Missing'
                ELSE initcap(t.primary_completion_date_type) END AS treatment_end_type,
           CASE WHEN t.completion_date IS NULL THEN 'Missing'
                ELSE initcap(t.completion_date_type) END AS end_type
    FROM dw.fact_trial f
    JOIN clean.trial t USING (nct_id)
    JOIN dw.dim_sponsor s USING (sponsor_key)
    WHERE t.overall_status NOT IN ('WITHDRAWN', 'NOT_YET_RECRUITING')
),
trial_month AS (
    SELECT p.*,
           m.month::date AS month,
           CASE WHEN m.month <= p.treatment_end_month THEN 'In treatment' ELSE 'In follow-up' END
               AS activity_status,
           CASE WHEN m.month <= p.treatment_end_month THEN p.treatment_end_type ELSE p.end_type END
               AS end_date_type
    FROM trial_period p
    CROSS JOIN LATERAL generate_series(
        p.start_month,
        least(p.end_month,
              (SELECT date_trunc('month', source_snapshot_date) - interval '1 month'
               FROM clean.etl_run)),
        interval '1 month') AS m(month)
)
SELECT clean.date_key((date_trunc('month', tm.month) + interval '1 month - 1 day')::date),
       b.country_key,
       tm.area_group_key,
       tm.phase_key,
       tm.sponsor_type_key,
       a.activity_status_key,
       3,                                                       -- audit: derived
       count(*),
       count(*) FILTER (WHERE tm.month = tm.start_month),
       count(*) FILTER (WHERE tm.month = tm.completion_month)
FROM trial_month tm
JOIN dw.bridge_country_group b USING (country_group_key)
JOIN dw.dim_activity_status a USING (activity_status, end_date_type)
GROUP BY 1, 2, 3, 4, 5, 6;

RESET work_mem;

-- Keys and constraints are added after loading: checking them once for the
-- whole table is much faster than row by row during the insert.
ALTER TABLE dw.fact_monthly_activity
    ADD PRIMARY KEY (month_key, country_key, area_group_key, phase_key,
                     sponsor_type_key, activity_status_key),
    ADD FOREIGN KEY (month_key)           REFERENCES dw.dim_date,
    ADD FOREIGN KEY (country_key)         REFERENCES dw.dim_country,
    ADD FOREIGN KEY (area_group_key)      REFERENCES dw.dim_therapeutic_area,
    ADD FOREIGN KEY (phase_key)           REFERENCES dw.dim_phase,
    ADD FOREIGN KEY (sponsor_type_key)    REFERENCES dw.dim_sponsor_type,
    ADD FOREIGN KEY (activity_status_key) REFERENCES dw.dim_activity_status,
    ADD FOREIGN KEY (audit_key)           REFERENCES dw.dim_audit;

CREATE INDEX ON dw.fact_monthly_activity (country_key);

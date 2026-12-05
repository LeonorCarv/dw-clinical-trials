-- =============================================================================
-- 02_fact_monthly_activity.sql
-- fact_monthly_activity: periodic snapshot, one row per
--   month x country x area group x phase x sponsor type x activity status.
--
-- AACT keeps only the current status of each trial, so the monthly picture is
-- rebuilt from the trial dates and the current status. The period of each
-- trial is first stored in clean.trial_activity_period (one row per trial),
-- so that every rule can be checked trial by trial.
--
-- Which trials:
--   * left out: withdrawn and not-yet-recruiting trials (they never started),
--     and trials with status UNKNOWN whose start date is only an estimate
--     (the source never confirmed that they started).
--
-- Period of each trial:
--   * active from its start month to the month of its final completion date
--     (or primary completion, if the final one is missing);
--   * in treatment up to the primary completion, in follow-up after it;
--   * ongoing trials (recruiting, active not recruiting, enrolling by
--     invitation, suspended) are still active at the snapshot date. When one
--     of their dates is an estimate that has already passed (e.g. recruiting,
--     but completion estimated for 2020), or is missing, the period is
--     extended to the last month of the snapshot (end date type 'Overdue' or
--     'Missing');
--   * other trials end at their date, actual or estimated (for status UNKNOWN
--     the estimate is the best information there is);
--   * months go up to the last full month before the AACT snapshot
--     (October 2026).
--
-- Measures:
--   active_trials     trials active in the month. SEMI-ADDITIVE: it can be
--                     summed over area group, phase, sponsor type and
--                     activity status, but NOT over months (like a bank
--                     balance: use the average or the value of one month).
--   trials_started    trials that started in the month: additive over
--                     months and the other dimensions.
--   trials_completed  trials that completed in the month: additive over
--                     months and the other dimensions. Only trials with
--                     status COMPLETED, in the month of their actual final
--                     completion date. Not counted: terminated trials,
--                     status UNKNOWN (the completion was never confirmed),
--                     and completed trials without a final completion date
--                     (157: the primary completion is not a substitute, it
--                     is often months earlier). These trials still end their
--                     active period at their last known date.
-- Countries: the country is part of the grain, so all three measures count a
-- trial once in each of its countries. Summed over countries they give
-- trial-country participations, not distinct trials: to count distinct trials
-- over several countries (a region, the world), use fact_trial.
-- =============================================================================

DROP TABLE IF EXISTS dw.fact_monthly_activity CASCADE;
DROP TABLE IF EXISTS clean.trial_activity_period;

-- -----------------------------------------------------------------------------
-- 1. Period of each trial
-- -----------------------------------------------------------------------------
CREATE TABLE clean.trial_activity_period AS
WITH params AS (
    SELECT source_snapshot_date                                                    AS snapshot_date,
           (date_trunc('month', source_snapshot_date) - interval '1 month')::date AS last_month
    FROM clean.etl_run
),
trial AS (
    SELECT t.*,
           p.snapshot_date,
           p.last_month,
           t.overall_status IN ('RECRUITING', 'ACTIVE_NOT_RECRUITING',
                                'ENROLLING_BY_INVITATION', 'SUSPENDED')    AS is_ongoing
    FROM clean.trial t
    CROSS JOIN params p
    WHERE t.overall_status NOT IN ('WITHDRAWN', 'NOT_YET_RECRUITING')
      AND NOT (t.overall_status = 'UNKNOWN' AND t.start_date_type = 'ESTIMATED')
),
period_end AS (
    SELECT t.*,
           -- end of the whole activity (final completion)
           CASE WHEN t.completion_date IS NULL AND t.is_ongoing THEN t.last_month
                WHEN t.completion_date IS NULL
                     THEN date_trunc('month', coalesce(t.primary_completion_date, t.start_date))::date
                WHEN t.is_ongoing AND t.completion_date_type = 'ESTIMATED'
                     AND t.completion_date < t.snapshot_date THEN t.last_month
                ELSE date_trunc('month', t.completion_date)::date
           END AS end_month,
           CASE WHEN t.completion_date IS NULL THEN 'Missing'
                WHEN t.is_ongoing AND t.completion_date_type = 'ESTIMATED'
                     AND t.completion_date < t.snapshot_date THEN 'Overdue'
                ELSE initcap(t.completion_date_type)
           END AS end_type,
           -- end of the treatment phase (primary completion)
           CASE WHEN t.primary_completion_date IS NULL THEN NULL
                WHEN t.is_ongoing AND t.primary_completion_date_type = 'ESTIMATED'
                     AND t.primary_completion_date < t.snapshot_date THEN t.last_month
                ELSE date_trunc('month', t.primary_completion_date)::date
           END AS primary_end_month,
           CASE WHEN t.primary_completion_date IS NULL THEN 'Missing'
                WHEN t.is_ongoing AND t.primary_completion_date_type = 'ESTIMATED'
                     AND t.primary_completion_date < t.snapshot_date THEN 'Overdue'
                ELSE initcap(t.primary_completion_date_type)
           END AS treatment_end_type
    FROM trial t
)
SELECT nct_id,
       overall_status,
       is_ongoing,
       date_trunc('month', start_date)::date                AS start_month,
       -- without a primary completion date the whole period is treatment
       least(coalesce(primary_end_month, end_month), end_month) AS treatment_end_month,
       treatment_end_type,
       end_month,
       end_type,
       -- completion confirmed by the status, with a known actual final date
       overall_status = 'COMPLETED' AND completion_date IS NOT NULL
       AND completion_date_type = 'ACTUAL'                      AS is_completed
FROM period_end;

ALTER TABLE clean.trial_activity_period ADD PRIMARY KEY (nct_id);


-- -----------------------------------------------------------------------------
-- 2. Monthly snapshot
-- -----------------------------------------------------------------------------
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
WITH trial_month AS (
    SELECT p.*,
           f.area_group_key,
           f.phase_key,
           s.sponsor_type_key,
           f.country_group_key,
           m.month::date AS month,
           CASE WHEN m.month <= p.treatment_end_month THEN 'In treatment' ELSE 'In follow-up' END
               AS activity_status,
           CASE WHEN m.month <= p.treatment_end_month THEN p.treatment_end_type ELSE p.end_type END
               AS end_date_type
    FROM clean.trial_activity_period p
    JOIN dw.fact_trial f  USING (nct_id)
    JOIN dw.dim_sponsor s USING (sponsor_key)
    CROSS JOIN LATERAL generate_series(
        p.start_month,
        least(p.end_month,
              (SELECT date_trunc('month', source_snapshot_date) - interval '1 month'
               FROM clean.etl_run)),
        interval '1 month') AS m(month)
)
SELECT clean.date_key((tm.month + interval '1 month - 1 day')::date),
       b.country_key,
       tm.area_group_key,
       tm.phase_key,
       tm.sponsor_type_key,
       a.activity_status_key,
       3,                                                       -- audit: derived
       count(*),
       count(*) FILTER (WHERE tm.month = tm.start_month),
       count(*) FILTER (WHERE tm.month = tm.end_month AND tm.is_completed)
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

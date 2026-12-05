-- =============================================================================
-- 09_dim_activity_status.sql
-- Activity status of a trial in a month (fact_monthly_activity only).
--
--   In treatment  between the start and the primary completion date
--                 (participants receive the intervention and the main
--                 outcome is measured)
--   In follow-up  between the primary completion and the final completion date
--
-- end_date_type describes the date that ends that period:
--   Actual     the date has happened and was confirmed
--   Estimated  a planned date (in the future, or a trial whose status is
--              unknown, so the planned date is the best information)
--   Overdue    the planned date has already passed, but the trial is still
--              ongoing according to its status (e.g. recruiting): the
--              period is extended up to the last month of the snapshot
--   Missing    the source has no date
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_activity_status CASCADE;

CREATE TABLE dw.dim_activity_status (
    activity_status_key smallint PRIMARY KEY,
    activity_status     text NOT NULL,
    end_date_type       text NOT NULL,
    description         text NOT NULL,
    UNIQUE (activity_status, end_date_type)
);

INSERT INTO dw.dim_activity_status VALUES
    (1, 'In treatment', 'Actual',    'Before the primary completion date (actual)'),
    (2, 'In treatment', 'Estimated', 'Before the primary completion date (estimated)'),
    (3, 'In treatment', 'Overdue',   'Still ongoing after the estimated primary completion date'),
    (4, 'In treatment', 'Missing',   'After the start, primary completion date missing'),
    (5, 'In follow-up', 'Actual',    'Between primary and final completion (actual end)'),
    (6, 'In follow-up', 'Estimated', 'Between primary and final completion (estimated end)'),
    (7, 'In follow-up', 'Overdue',   'Still ongoing after the estimated final completion date'),
    (8, 'In follow-up', 'Missing',   'After the primary completion, final completion date missing');

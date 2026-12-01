-- =============================================================================
-- 09_dim_activity_status.sql
-- Activity status of a trial in a month (fact_monthly_activity only).
--
--   In treatment  between the start and the primary completion date
--                 (participants receive the intervention and the main
--                 outcome is measured)
--   In follow-up  between the primary completion and the final completion date
--
-- end_date_type says whether the end of that period is an actual date or an
-- estimate (an ongoing trial, or one whose status was not updated), or is
-- missing in the source.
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
    (3, 'In treatment', 'Missing',   'After the start, primary completion date missing'),
    (4, 'In follow-up', 'Actual',    'Between primary and final completion (actual end)'),
    (5, 'In follow-up', 'Estimated', 'Between primary and final completion (estimated end)'),
    (6, 'In follow-up', 'Missing',   'After the primary completion, final completion date missing');

-- =============================================================================
-- 01_dim_date.sql
-- Date dimension (conformed), shared by the three fact tables:
--   fact_trial             5 roles, as views: dim_registration_date,
--                          dim_start_date, dim_primary_completion_date,
--                          dim_completion_date, dim_results_posted_date
--   fact_monthly_activity  month level: view dim_month (last day of each month)
--   agg_trials_year        year level:  view dim_year  (last day of each year)
--
-- One row per day, from 1 January of the first year to 31 December of the
-- last year found in the trial dates, plus row 0 = "No date" (date missing,
-- or event that has not happened, e.g. results not posted).
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_date CASCADE;

CREATE TABLE dw.dim_date (
    date_key          integer PRIMARY KEY,   -- yyyymmdd; 0 = no date
    full_date         date UNIQUE,
    day_of_month      smallint,
    day_of_week       smallint,              -- 1 = Monday ... 7 = Sunday
    day_name          text NOT NULL,
    is_weekend        boolean,
    month_number      smallint,
    month_name        text NOT NULL,
    year_month        text NOT NULL,         -- e.g. 2024-03
    quarter           smallint,
    year_quarter      text NOT NULL,         -- e.g. 2024-Q1
    semester          smallint,
    year              smallint,
    is_month_end      boolean NOT NULL,
    is_year_end       boolean NOT NULL,
    final_rule_period text NOT NULL          -- before / after the US Final Rule (18 Jan 2017)
);

INSERT INTO dw.dim_date
SELECT to_char(d, 'YYYYMMDD')::integer,
       d,
       extract(day FROM d),
       extract(isodow FROM d),
       to_char(d, 'FMDay'),
       extract(isodow FROM d) IN (6, 7),
       extract(month FROM d),
       to_char(d, 'FMMonth'),
       to_char(d, 'YYYY-MM'),
       extract(quarter FROM d),
       to_char(d, 'YYYY-"Q"Q'),
       CASE WHEN extract(month FROM d) <= 6 THEN 1 ELSE 2 END,
       extract(year FROM d),
       d = (date_trunc('month', d) + interval '1 month - 1 day')::date,
       to_char(d, 'MM-DD') = '12-31',
       CASE WHEN d < DATE '2017-01-18' THEN 'Before Final Rule' ELSE 'After Final Rule' END
FROM (
    SELECT min(least(study_first_submitted_date, start_date, primary_completion_date,
                     completion_date, results_first_posted_date)) AS first_date,
           max(greatest(study_first_submitted_date, start_date, primary_completion_date,
                        completion_date, results_first_posted_date)) AS last_date
    FROM clean.trial
) r,
LATERAL generate_series(date_trunc('year', r.first_date),
                        date_trunc('year', r.last_date) + interval '1 year - 1 day',
                        interval '1 day') AS g(ts),
LATERAL (SELECT ts::date AS d) x;

INSERT INTO dw.dim_date VALUES
    (0, NULL, NULL, NULL, 'No date', NULL, NULL, 'No date', 'No date', NULL, 'No date',
     NULL, NULL, false, false, 'No date');


-- Role-playing views: the same dimension under five names, with every column
-- renamed (e.g. start_date_key, start_year), so that one query can use
-- several dates of the same trial.
DO $$
DECLARE
    role_name text;
    cols      text;
BEGIN
    FOREACH role_name IN ARRAY ARRAY['registration', 'start', 'primary_completion',
                                     'completion', 'results_posted'] LOOP
        SELECT string_agg(format('%I AS %I', column_name,
                                 role_name || '_' || replace(column_name, 'full_date', 'date')),
                          ', ' ORDER BY ordinal_position)
        INTO cols
        FROM information_schema.columns
        WHERE table_schema = 'dw' AND table_name = 'dim_date';

        EXECUTE format('CREATE VIEW dw.%I AS SELECT %s FROM dw.dim_date',
                       'dim_' || role_name || '_date', cols);
    END LOOP;
END $$;


-- Shrunken (rollup) views for the month and year levels. They keep only the
-- attributes of that level, and are conformed with dim_date by construction.
CREATE VIEW dw.dim_month AS
SELECT date_key AS month_key, year_month, month_number, month_name,
       quarter, year_quarter, semester, year, final_rule_period
FROM dw.dim_date
WHERE is_month_end;

CREATE VIEW dw.dim_year AS
SELECT date_key AS year_key, year
FROM dw.dim_date
WHERE is_year_end;

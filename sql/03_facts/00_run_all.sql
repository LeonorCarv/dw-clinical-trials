-- =============================================================================
-- 00_run_all.sql
-- Builds the three fact tables, then runs the checks (psql only):
--   psql -U postgres -d aact -f sql/03_facts/00_run_all.sql
-- In pgAdmin, open and run files 01 to 04 in order instead.
-- Requires the dimensions (sql/02_dimensions/00_run_all.sql).
-- =============================================================================

\set ON_ERROR_STOP on
\pset pager off
SET client_encoding = 'UTF8';
SET client_min_messages = warning;

\ir 01_fact_trial.sql
\ir 02_fact_monthly_activity.sql
\ir 03_agg_trials_year.sql
ANALYZE dw.fact_trial, dw.fact_monthly_activity, dw.agg_trials_year;
\ir 04_check_facts.sql

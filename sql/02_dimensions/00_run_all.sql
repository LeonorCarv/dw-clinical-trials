-- =============================================================================
-- 00_run_all.sql
-- Builds all dimensions and bridges, then runs the checks (psql only):
--   psql -U postgres -d aact -f sql/02_dimensions/00_run_all.sql
-- In pgAdmin, open and run files 01 to 10 in order instead.
-- Requires the clean schema (sql/01_staging/04_clean.sql).
-- =============================================================================

\set ON_ERROR_STOP on
\pset pager off
SET client_encoding = 'UTF8';
SET client_min_messages = warning;

\ir 01_dim_date.sql
\ir 02_dim_therapeutic_area.sql
\ir 03_dim_phase.sql
\ir 04_dim_sponsor.sql
\ir 05_dim_audit.sql
\ir 06_dim_country.sql
\ir 07_dim_condition.sql
\ir 08_junk_dimensions.sql
\ir 09_dim_activity_status.sql
\ir 10_check_dimensions.sql

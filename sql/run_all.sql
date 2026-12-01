-- =============================================================================
-- run_all.sql
-- Builds the whole warehouse from the loaded extract, with every check:
--   1. cleaning           (01_staging/04_clean.sql, 05_check_clean.sql)
--   2. dimensions         (02_dimensions/)
--   3. fact tables        (03_facts/)
--
-- Run with psql from the repository root (about 4 minutes):
--   psql -U postgres -d aact -f sql/run_all.sql
-- Requires the staging tables loaded (README, Getting the data).
-- Every check printed must show ok = t.
-- =============================================================================

\set ON_ERROR_STOP on
\pset pager off
SET client_encoding = 'UTF8';
SET client_min_messages = warning;

\echo '== 1/3 Cleaning =='
\ir 01_staging/04_clean.sql
\ir 01_staging/05_check_clean.sql

\echo '== 2/3 Dimensions =='
\ir 02_dimensions/00_run_all.sql

\echo '== 3/3 Fact tables =='
\ir 03_facts/00_run_all.sql

\echo '== Done =='

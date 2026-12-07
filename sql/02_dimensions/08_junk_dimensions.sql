-- =============================================================================
-- 08_junk_dimensions.sql
-- Small descriptive dimensions of fact_trial. Each is a "junk" dimension:
-- one row per combination of values that actually occurs in the data, so the
-- fact table needs one key instead of many low-cardinality columns.
--
--   dim_trial_status          overall status x enrollment type x enrollment size x date types
--   dim_design                allocation x model x purpose x masking
--   dim_population            sex x age groups x healthy volunteers x minimum age band
--   dim_intervention_profile  combination of intervention types (drug, device, ...)
--
-- For each one, clean.key_<name> holds the key of every trial (used to load
-- fact_trial).
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_trial_status, dw.dim_design, dw.dim_population,
                     dw.dim_intervention_profile CASCADE;
DROP TABLE IF EXISTS clean.key_trial_status, clean.key_design, clean.key_population,
                     clean.key_intervention_profile;

-- Readable label for an AACT code: 'SINGLE_GROUP' -> 'Single group'.
CREATE OR REPLACE FUNCTION clean.code_label(code text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE code
               WHEN 'NON_RANDOMIZED'        THEN 'Non-randomized'
               WHEN 'ACTIVE_NOT_RECRUITING' THEN 'Active, not recruiting'
               WHEN 'NONE'                  THEN 'None (open label)'
               ELSE upper(left(replace(code, '_', ' '), 1)) || lower(substr(replace(code, '_', ' '), 2))
           END
$$;


-- -----------------------------------------------------------------------------
-- Trial status
-- -----------------------------------------------------------------------------
-- Besides the status, it says whether the participants and each milestone
-- date of fact_trial are actual or estimated (or missing). An estimated date
-- can be in the past: e.g. a recruiting trial whose completion was estimated
-- for 2020. Filter on these attributes to count only actual events.
--
-- enrollment_size marks the 105 trials with more than 100,000 participants
-- (real mass vaccination, mass drug administration and behavioural nudge
-- studies; see clean.trial.is_large_enrollment). They are only 0.09% of the
-- trials but more than half of the actual participants, so any sum of
-- participants should be checked with and without them.
DROP TABLE IF EXISTS tmp_status;
CREATE TEMP TABLE tmp_status AS
SELECT nct_id,
       overall_status                                    AS status_code,
       coalesce(enrollment_type, 'UNKNOWN')               AS enrollment_type_code,
       CASE WHEN enrollment IS NULL   THEN 'Missing'
            WHEN is_large_enrollment  THEN 'Over 100,000'
            ELSE 'Up to 100,000' END                      AS enrollment_size,
       coalesce(initcap(start_date_type), 'Missing')      AS start_date_type,
       coalesce(initcap(primary_completion_date_type), 'Missing') AS primary_completion_date_type,
       coalesce(initcap(completion_date_type), 'Missing') AS completion_date_type
FROM clean.trial;

CREATE TABLE dw.dim_trial_status (
    status_key                   smallint PRIMARY KEY,
    status_code                  text NOT NULL,
    overall_status               text NOT NULL,
    status_group                 text NOT NULL,
    enrollment_type_code         text NOT NULL,
    enrollment_type              text NOT NULL,   -- participants actual or estimated
    enrollment_size              text NOT NULL,   -- Up to 100,000 / Over 100,000 / Missing
    is_large_enrollment          boolean NOT NULL, -- more than 100,000 participants
    start_date_type              text NOT NULL,   -- Actual / Estimated / Missing
    primary_completion_date_type text NOT NULL,
    completion_date_type         text NOT NULL,
    UNIQUE (status_code, enrollment_type_code, enrollment_size, start_date_type,
            primary_completion_date_type, completion_date_type)
);

INSERT INTO dw.dim_trial_status
SELECT row_number() OVER (ORDER BY status_code, enrollment_type_code, enrollment_size,
                                   start_date_type, primary_completion_date_type,
                                   completion_date_type),
       status_code,
       clean.code_label(status_code),
       CASE WHEN status_code IN ('NOT_YET_RECRUITING', 'RECRUITING',
                                 'ENROLLING_BY_INVITATION', 'ACTIVE_NOT_RECRUITING') THEN 'Ongoing'
            WHEN status_code = 'COMPLETED' THEN 'Completed'
            WHEN status_code IN ('TERMINATED', 'SUSPENDED', 'WITHDRAWN') THEN 'Stopped or suspended'
            ELSE 'Unknown (not verified for 2 years)' END,
       enrollment_type_code,
       clean.code_label(enrollment_type_code),
       enrollment_size,
       enrollment_size = 'Over 100,000',
       start_date_type,
       primary_completion_date_type,
       completion_date_type
FROM (SELECT DISTINCT status_code, enrollment_type_code, enrollment_size, start_date_type,
                      primary_completion_date_type, completion_date_type
      FROM tmp_status) s;

CREATE TABLE clean.key_trial_status AS
SELECT t.nct_id, d.status_key
FROM tmp_status t
JOIN dw.dim_trial_status d USING (status_code, enrollment_type_code, enrollment_size,
                                  start_date_type, primary_completion_date_type,
                                  completion_date_type);

ALTER TABLE clean.key_trial_status ADD PRIMARY KEY (nct_id);


-- -----------------------------------------------------------------------------
-- Design
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_design;
CREATE TEMP TABLE tmp_design AS
SELECT nct_id,
       clean.code_label(allocation)         AS allocation,
       clean.code_label(intervention_model) AS intervention_model,
       clean.code_label(primary_purpose)    AS primary_purpose,
       clean.code_label(masking)            AS masking,
       CASE WHEN is_blinded THEN 'Blinded'
            WHEN NOT is_blinded THEN 'Open label'
            ELSE 'Unknown' END              AS blinding
FROM clean.design;

CREATE TABLE dw.dim_design (
    design_key         smallint PRIMARY KEY,
    allocation         text NOT NULL,
    intervention_model text NOT NULL,
    primary_purpose    text NOT NULL,
    masking            text NOT NULL,
    blinding           text NOT NULL,
    UNIQUE (allocation, intervention_model, primary_purpose, masking)
);

INSERT INTO dw.dim_design
SELECT row_number() OVER (ORDER BY allocation, intervention_model, primary_purpose, masking),
       allocation, intervention_model, primary_purpose, masking, blinding
FROM (SELECT DISTINCT allocation, intervention_model, primary_purpose, masking, blinding
      FROM tmp_design) d;

CREATE TABLE clean.key_design AS
SELECT t.nct_id, d.design_key
FROM tmp_design t
JOIN dw.dim_design d USING (allocation, intervention_model, primary_purpose, masking);

ALTER TABLE clean.key_design ADD PRIMARY KEY (nct_id);


-- -----------------------------------------------------------------------------
-- Population
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_population;
CREATE TEMP TABLE tmp_population AS
SELECT nct_id,
       clean.code_label(sex) AS sex,
       child                 AS includes_children,
       adult                 AS includes_adults,
       older_adult           AS includes_older_adults,
       CASE WHEN accepts_healthy_volunteers THEN 'Accepted'
            WHEN NOT accepts_healthy_volunteers THEN 'Not accepted'
            ELSE 'Unknown' END AS healthy_volunteers,
       CASE WHEN coalesce(min_age_years, 0) = 0 THEN 'No minimum'
            WHEN min_age_years < 18 THEN 'Under 18'
            WHEN min_age_years < 65 THEN '18 to 64'
            ELSE '65 or over' END AS min_age_band
FROM clean.eligibility;

CREATE TABLE dw.dim_population (
    population_key        smallint PRIMARY KEY,
    sex                   text NOT NULL,
    age_groups            text NOT NULL,
    includes_children     boolean NOT NULL,   -- under 18
    includes_adults       boolean NOT NULL,   -- 18 to 64
    includes_older_adults boolean NOT NULL,   -- 65 or over
    healthy_volunteers    text NOT NULL,
    min_age_band          text NOT NULL,
    UNIQUE (sex, includes_children, includes_adults, includes_older_adults,
            healthy_volunteers, min_age_band)
);

INSERT INTO dw.dim_population
SELECT row_number() OVER (ORDER BY sex, includes_children DESC, includes_adults DESC,
                                   includes_older_adults DESC, healthy_volunteers, min_age_band),
       sex,
       coalesce(nullif(concat_ws(' + ',
                                 CASE WHEN includes_children     THEN 'Children' END,
                                 CASE WHEN includes_adults       THEN 'Adults' END,
                                 CASE WHEN includes_older_adults THEN 'Older adults' END), ''),
                'Unknown'),
       includes_children, includes_adults, includes_older_adults,
       healthy_volunteers, min_age_band
FROM (SELECT DISTINCT sex, includes_children, includes_adults, includes_older_adults,
                      healthy_volunteers, min_age_band
      FROM tmp_population) p;

CREATE TABLE clean.key_population AS
SELECT t.nct_id, d.population_key
FROM tmp_population t
JOIN dw.dim_population d USING (sex, includes_children, includes_adults, includes_older_adults,
                                healthy_volunteers, min_age_band);

ALTER TABLE clean.key_population ADD PRIMARY KEY (nct_id);


-- -----------------------------------------------------------------------------
-- Intervention profile
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS tmp_profile;
CREATE TEMP TABLE tmp_profile AS
SELECT nct_id,
       string_agg(clean.code_label(intervention_type), ' + '
                  ORDER BY clean.code_label(intervention_type)) AS profile_name,
       count(*)                                                AS n_types
FROM clean.trial_intervention_type
GROUP BY nct_id;

CREATE TABLE dw.dim_intervention_profile (
    intervention_profile_key smallint PRIMARY KEY,
    profile_name             text NOT NULL UNIQUE,  -- e.g. 'Drug + Procedure'
    profile_group            text NOT NULL,         -- the type, or 'Several types'
    n_types                  smallint NOT NULL,
    has_drug                 boolean NOT NULL,
    has_biological           boolean NOT NULL,
    has_device               boolean NOT NULL,
    has_procedure            boolean NOT NULL,
    has_radiation            boolean NOT NULL,
    has_behavioral           boolean NOT NULL,
    has_dietary_supplement   boolean NOT NULL,
    has_diagnostic_test      boolean NOT NULL,
    has_genetic              boolean NOT NULL,
    has_combination_product  boolean NOT NULL,
    has_other                boolean NOT NULL
);

INSERT INTO dw.dim_intervention_profile
SELECT row_number() OVER (ORDER BY n_types, profile_name),
       profile_name,
       CASE WHEN n_types = 1 THEN profile_name ELSE 'Several types' END,
       n_types,
       ' + ' || profile_name || ' + ' LIKE '% Drug + %',
       ' + ' || profile_name || ' + ' LIKE '% Biological + %',
       ' + ' || profile_name || ' + ' LIKE '% Device + %',
       ' + ' || profile_name || ' + ' LIKE '% Procedure + %',
       ' + ' || profile_name || ' + ' LIKE '% Radiation + %',
       ' + ' || profile_name || ' + ' LIKE '% Behavioral + %',
       ' + ' || profile_name || ' + ' LIKE '% Dietary supplement + %',
       ' + ' || profile_name || ' + ' LIKE '% Diagnostic test + %',
       ' + ' || profile_name || ' + ' LIKE '% Genetic + %',
       ' + ' || profile_name || ' + ' LIKE '% Combination product + %',
       ' + ' || profile_name || ' + ' LIKE '% Other + %'
FROM (SELECT DISTINCT profile_name, n_types FROM tmp_profile) p;

CREATE TABLE clean.key_intervention_profile AS
SELECT t.nct_id, d.intervention_profile_key
FROM tmp_profile t
JOIN dw.dim_intervention_profile d USING (profile_name);

ALTER TABLE clean.key_intervention_profile ADD PRIMARY KEY (nct_id);
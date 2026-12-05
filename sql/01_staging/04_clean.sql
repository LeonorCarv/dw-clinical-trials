-- =============================================================================
-- 04_clean.sql
-- Cleans the project extract (schema staging) into a new schema, clean.
--
-- * The staging tables are never changed: the dimensions and facts are built
--   from clean only.
-- * Every value a correction rule changes is logged in clean.dq_issue
--   (trial, table, column, rule, old value, new value).
-- * The script can be run again: it drops and recreates the clean schema.
--
-- Run after loading the extract (README, option A or B), e.g. with psql:
--   psql -U postgres -d aact -f sql/01_staging/04_clean.sql
-- The rules are explained in sql/01_staging/README.md.
-- =============================================================================

SET client_encoding = 'UTF8';

DROP SCHEMA IF EXISTS clean CASCADE;
CREATE SCHEMA clean;


-- =============================================================================
-- 1. Control and reference tables
-- =============================================================================

-- One row per run of this script; used later by the Audit dimension.
CREATE TABLE clean.etl_run (
    run_id               integer PRIMARY KEY,
    run_timestamp        timestamp NOT NULL,
    source_snapshot_date date NOT NULL,
    script_name          text NOT NULL
);
INSERT INTO clean.etl_run
VALUES (1, now()::timestamp(0), DATE '2026-11-22', 'sql/01_staging/04_clean.sql');

-- Log of every value changed by a correction rule.
CREATE TABLE clean.dq_issue (
    issue_id    serial PRIMARY KEY,
    nct_id      varchar NOT NULL,
    table_name  text NOT NULL,
    column_name text NOT NULL,
    rule        text NOT NULL,
    old_value   text,
    new_value   text
);

-- Values corrected by hand after reviewing the trials with more than
-- 1,000,000 participants (the others are real mass vaccination, mass drug
-- administration or behavioural nudge studies, and are kept).
CREATE TABLE clean.manual_fix (
    nct_id      varchar,
    column_name text,
    new_value   text,
    reason      text NOT NULL,
    PRIMARY KEY (nct_id, column_name)
);
INSERT INTO clean.manual_fix VALUES
    ('NCT02361008', 'enrollment', NULL,
     '20,121,212 participants in a single-site surgical trial; the value looks like a date (2012-12-12).'),
    ('NCT05456022', 'enrollment', NULL,
     '1,000,000 anticipated participants in a single-site phase 2 drug trial.');

-- Country names that are outdated or written in an unusual way.
CREATE TABLE clean.country_name_map (
    raw_name   text PRIMARY KEY,
    clean_name text NOT NULL
);
INSERT INTO clean.country_name_map VALUES
    ('Burma',                 'Myanmar'),
    ('Côte d’Ivoire',         'Côte d''Ivoire'),
    ('Serbia and Montenegro', 'Serbia'),
    ('Turkey (Türkiye)',      'Türkiye');

-- Parent company of the main industry sponsors. The same company appears
-- under many names (subsidiaries, countries, legal suffixes), e.g.
-- 'Janssen Research & Development, LLC' or 'Seagen, a wholly owned
-- subsidiary of Pfizer'. Case-insensitive regular expressions, applied to
-- INDUSTRY sponsors only (so that 'University of Rochester' is not Roche);
-- the first match by priority wins.
CREATE TABLE clean.sponsor_group_rule (
    priority      integer PRIMARY KEY,
    pattern       text NOT NULL,
    sponsor_group text NOT NULL
);
INSERT INTO clean.sponsor_group_rule VALUES
    ( 1, 'viatris|mylan|upjohn',                                      'Viatris'),
    ( 2, 'merck kgaa|emd serono',                                     'Merck KGaA'),
    ( 3, 'merck sharp|\mmsd\M|merck & co',                            'Merck & Co. (MSD)'),
    ( 4, 'pfizer|seagen|array biopharma|hospira|wyeth',               'Pfizer'),
    ( 5, 'hoffmann-la roche|\mroche\M|genentech|chugai',              'Roche'),
    ( 6, 'novartis',                                                  'Novartis'),
    ( 7, 'astrazeneca|medimmune|alexion',                             'AstraZeneca'),
    ( 8, 'glaxosmithkline|\mgsk\M|viiv|tesaro',                       'GSK'),
    ( 9, 'sanofi|genzyme',                                            'Sanofi'),
    (10, 'bristol-myers|bristol myers|celgene|juno therapeutics|mirati', 'Bristol Myers Squibb'),
    (11, 'abbvie|allergan|pharmacyclics',                             'AbbVie'),
    (12, 'janssen|johnson & johnson|actelion|ethicon|depuy',          'Johnson & Johnson'),
    (13, 'eli lilly|\mlilly\M|loxo oncology',                         'Eli Lilly'),
    (14, '\mbayer\M',                                                 'Bayer'),
    (15, 'boehringer',                                                'Boehringer Ingelheim'),
    (16, 'takeda|\mshire\M|millennium pharmaceuticals',               'Takeda'),
    (17, '\mamgen\M',                                                 'Amgen'),
    (18, 'gilead|\mkite pharma',                                      'Gilead Sciences'),
    (19, 'novo nordisk',                                              'Novo Nordisk'),
    (20, 'daiichi',                                                   'Daiichi Sankyo'),
    (21, 'astellas',                                                  'Astellas'),
    (22, '\meisai\M',                                                 'Eisai'),
    (23, '\mbiogen\M',                                                'Biogen'),
    (24, 'regeneron',                                                 'Regeneron'),
    (25, 'medtronic',                                                 'Medtronic'),
    (26, '\mabbott\M',                                                'Abbott'),
    (27, 'boston scientific',                                         'Boston Scientific'),
    (28, 'hengrui',                                                   'Jiangsu Hengrui'),
    (29, 'beigene',                                                   'BeiGene'),
    (30, '\motsuka\M',                                                'Otsuka'),
    (31, '\mipsen\M',                                                 'Ipsen'),
    (32, '\mservier\M',                                               'Servier'),
    (33, '\mucb\M',                                                   'UCB'),
    (34, 'moderna',                                                   'Moderna'),
    (35, 'biontech',                                                  'BioNTech'),
    (36, '\mteva\M',                                                  'Teva'),
    (37, 'edwards lifesciences',                                      'Edwards Lifesciences');

-- MeSH category of frequent condition terms that are missing from the
-- mesh_tree extract (newer MeSH terms, e.g. COVID-19).
CREATE TABLE clean.mesh_category_fix (
    mesh_term     text PRIMARY KEY,
    category_code text NOT NULL
);
INSERT INTO clean.mesh_category_fix VALUES
    ('COVID-19',                                          'C02'),
    ('Post-Acute COVID-19 Syndrome',                      'C02'),
    ('Infections',                                        'C01'),
    ('Community-Acquired Pneumonia',                      'C08'),
    ('Respiratory Distress Syndrome',                     'C08'),
    ('Bronchiolitis Obliterans Syndrome',                 'C08'),
    ('Ischemic Stroke',                                   'C10'),
    ('Parkinson Disease 4, Autosomal Dominant Lewy Body', 'C10'),
    ('Chronic Limb-Threatening Ischemia',                 'C14'),
    ('Mesothelioma, Malignant',                           'C04'),
    ('Non-Muscle Invasive Bladder Neoplasms',             'C04'),
    ('Uveal Melanoma',                                    'C04');

-- Converts an AACT age ('18 Years', '6 Months', '28 Days', ...) to years.
-- Returns NULL for an empty value (no age limit).
CREATE FUNCTION clean.age_in_years(age text) RETURNS numeric
LANGUAGE sql IMMUTABLE AS $$
    SELECT round(split_part(age, ' ', 1)::numeric /
                 CASE regexp_replace(split_part(age, ' ', 2), 's$', '')
                     WHEN 'Year'   THEN 1
                     WHEN 'Month'  THEN 12
                     WHEN 'Week'   THEN 52.1786
                     WHEN 'Day'    THEN 365.25
                     WHEN 'Hour'   THEN 8766
                     WHEN 'Minute' THEN 525960
                 END, 3)
    WHERE age ~ '^[0-9.]+ (Year|Month|Week|Day|Hour|Minute)s?$'
$$;


-- =============================================================================
-- 2. Trials (one row per trial)
-- =============================================================================

-- 2.1 Copy with standardised codes and the lead sponsor.
--     phase: 'NA' (not a drug trial) -> NOT_APPLICABLE, missing -> UNKNOWN.
CREATE TABLE clean.trial AS
SELECT t.nct_id,
       t.brief_title,
       t.overall_status,
       CASE WHEN t.phase = 'NA' THEN 'NOT_APPLICABLE'
            ELSE coalesce(t.phase, 'UNKNOWN') END        AS phase,
       regexp_replace(trim(s.sponsor_name), '\s+', ' ', 'g') AS lead_sponsor_name,
       s.agency_class                                    AS lead_agency_class,
       t.enrollment,
       t.enrollment_type,
       NULL::integer                                     AS participants_actual,
       NULL::integer                                     AS participants_anticipated,
       NULL::boolean                                     AS is_large_enrollment,
       t.number_of_arms,
       t.number_of_facilities                            AS n_sites,
       t.study_first_submitted_date,
       t.start_date,
       t.start_date_type,
       t.primary_completion_date,
       t.primary_completion_date_type,
       t.completion_date,
       t.completion_date_type,
       t.results_first_submitted_date,
       t.results_first_posted_date,
       t.last_update_submitted_date,
       t.were_results_reported                           AS has_results,
       NULL::numeric(6,1)                                AS duration_months,
       NULL::numeric(6,1)                                AS months_to_results,
       t.is_fda_regulated_drug,
       t.is_fda_regulated_device,
       t.has_us_facility
FROM staging.trials t
LEFT JOIN staging.sponsors s
       ON s.nct_id = t.nct_id AND s.lead_or_collaborator = 'lead';

ALTER TABLE clean.trial ADD PRIMARY KEY (nct_id);

-- 2.2 Enrollment corrected by hand (clean.manual_fix).
INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT t.nct_id, 'trial', 'enrollment', 'manual_fix', t.enrollment::text, f.new_value
FROM clean.trial t
JOIN clean.manual_fix f ON f.nct_id = t.nct_id AND f.column_name = 'enrollment';

UPDATE clean.trial t
SET enrollment = f.new_value::integer,
    enrollment_type = CASE WHEN f.new_value IS NULL THEN NULL ELSE t.enrollment_type END
FROM clean.manual_fix f
WHERE f.nct_id = t.nct_id AND f.column_name = 'enrollment';

-- 2.3 Missing enrollment type: finished trials report the actual number,
--     the others an estimate.
INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'trial', 'enrollment_type', 'type_imputed', NULL,
       CASE WHEN overall_status IN ('COMPLETED', 'TERMINATED') THEN 'ACTUAL' ELSE 'ESTIMATED' END
FROM clean.trial
WHERE enrollment IS NOT NULL AND enrollment_type IS NULL;

UPDATE clean.trial
SET enrollment_type = CASE WHEN overall_status IN ('COMPLETED', 'TERMINATED')
                           THEN 'ACTUAL' ELSE 'ESTIMATED' END
WHERE enrollment IS NOT NULL AND enrollment_type IS NULL;

-- 2.4 Placeholder end dates (year 2090 or later, e.g. 2099-12-31) -> NULL.
INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'trial', 'completion_date', 'placeholder_date', completion_date::text, NULL
FROM clean.trial WHERE completion_date >= DATE '2090-01-01'
UNION ALL
SELECT nct_id, 'trial', 'primary_completion_date', 'placeholder_date', primary_completion_date::text, NULL
FROM clean.trial WHERE primary_completion_date >= DATE '2090-01-01';

UPDATE clean.trial SET completion_date = NULL, completion_date_type = NULL
WHERE completion_date >= DATE '2090-01-01';
UPDATE clean.trial SET primary_completion_date = NULL, primary_completion_date_type = NULL
WHERE primary_completion_date >= DATE '2090-01-01';

-- 2.5 End date before the start date -> NULL. Almost all are withdrawn
--     trials (they never started; the "end" is the withdrawal date).
INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'trial', 'completion_date', 'end_before_start', completion_date::text, NULL
FROM clean.trial WHERE completion_date < start_date
UNION ALL
SELECT nct_id, 'trial', 'primary_completion_date', 'end_before_start', primary_completion_date::text, NULL
FROM clean.trial WHERE primary_completion_date < start_date;

UPDATE clean.trial SET completion_date = NULL, completion_date_type = NULL
WHERE completion_date < start_date;
UPDATE clean.trial SET primary_completion_date = NULL, primary_completion_date_type = NULL
WHERE primary_completion_date < start_date;

-- 2.6 Primary completion after the (final) completion date -> set equal to
--     the completion date (the primary outcome cannot end after the trial).
INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'trial', 'primary_completion_date', 'primary_after_completion',
       primary_completion_date::text, completion_date::text
FROM clean.trial WHERE primary_completion_date > completion_date;

UPDATE clean.trial
SET primary_completion_date = completion_date,
    primary_completion_date_type = completion_date_type
WHERE primary_completion_date > completion_date;

-- 2.7 Missing date types (older records). A date is taken as actual, except:
--     * a date after the AACT snapshot can only be an estimate;
--     * withdrawn and not-yet-recruiting trials never started, so their
--       start date is an estimate;
--     * status UNKNOWN does not confirm that the trial started or ended. If
--       the date is in a month after the last update of the record, nobody
--       confirmed it, so it is an estimate (e.g. NCT00904254: last updated in
--       February 2012, start date January 2015). In the source, actual dates
--       of UNKNOWN trials practically never come after the last update.
CREATE FUNCTION clean.imputed_date_type(d date, overall_status text, last_update date)
RETURNS text LANGUAGE sql STABLE AS $$
    SELECT CASE WHEN d > (SELECT source_snapshot_date FROM clean.etl_run) THEN 'ESTIMATED'
                WHEN overall_status = 'UNKNOWN'
                     AND date_trunc('month', d) > date_trunc('month', last_update) THEN 'ESTIMATED'
                ELSE 'ACTUAL' END
$$;

INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'trial', 'start_date_type', 'type_imputed', NULL,
       CASE WHEN overall_status IN ('WITHDRAWN', 'NOT_YET_RECRUITING') THEN 'ESTIMATED'
            ELSE clean.imputed_date_type(start_date, overall_status, last_update_submitted_date) END
FROM clean.trial WHERE start_date IS NOT NULL AND start_date_type IS NULL
UNION ALL
SELECT nct_id, 'trial', 'primary_completion_date_type', 'type_imputed', NULL,
       clean.imputed_date_type(primary_completion_date, overall_status, last_update_submitted_date)
FROM clean.trial WHERE primary_completion_date IS NOT NULL AND primary_completion_date_type IS NULL
UNION ALL
SELECT nct_id, 'trial', 'completion_date_type', 'type_imputed', NULL,
       clean.imputed_date_type(completion_date, overall_status, last_update_submitted_date)
FROM clean.trial WHERE completion_date IS NOT NULL AND completion_date_type IS NULL;

UPDATE clean.trial
SET start_date_type = CASE WHEN overall_status IN ('WITHDRAWN', 'NOT_YET_RECRUITING') THEN 'ESTIMATED'
                           ELSE clean.imputed_date_type(start_date, overall_status, last_update_submitted_date) END
WHERE start_date IS NOT NULL AND start_date_type IS NULL;

UPDATE clean.trial
SET primary_completion_date_type = clean.imputed_date_type(primary_completion_date, overall_status, last_update_submitted_date)
WHERE primary_completion_date IS NOT NULL AND primary_completion_date_type IS NULL;

UPDATE clean.trial
SET completion_date_type = clean.imputed_date_type(completion_date, overall_status, last_update_submitted_date)
WHERE completion_date IS NOT NULL AND completion_date_type IS NULL;

-- 2.8 Derived measures (no values are changed, so nothing is logged).
--     participants_actual / _anticipated: enrollment split by its type.
--     is_large_enrollment: more than 100,000 participants (real but extreme
--       values; check results with and without them).
--     duration_months: start to completion, only when both dates are actual
--       and the trial was not withdrawn.
--     months_to_results: primary completion to results submission (the US
--       law asks for results within 12 months); NULL if results came first.
UPDATE clean.trial
SET participants_actual      = CASE WHEN enrollment_type = 'ACTUAL'    THEN enrollment END,
    participants_anticipated = CASE WHEN enrollment_type = 'ESTIMATED' THEN enrollment END,
    is_large_enrollment      = coalesce(enrollment > 100000, false),
    duration_months = CASE WHEN start_date_type = 'ACTUAL'
                            AND completion_date_type = 'ACTUAL'
                            AND overall_status <> 'WITHDRAWN'
                           THEN round((completion_date - start_date) / 30.4375, 1) END,
    months_to_results = CASE WHEN results_first_submitted_date >= primary_completion_date
                             THEN round((results_first_submitted_date - primary_completion_date) / 30.4375, 1) END;


-- =============================================================================
-- 3. Sponsors (lead sponsors only, as in the model)
-- =============================================================================

CREATE TABLE clean.sponsor AS
SELECT s.sponsor_name,
       s.agency_class,
       coalesce(
           (SELECT r.sponsor_group
            FROM clean.sponsor_group_rule r
            WHERE s.agency_class = 'INDUSTRY'
              AND s.sponsor_name ~* r.pattern
            ORDER BY r.priority
            LIMIT 1),
           s.sponsor_name) AS sponsor_group
FROM (SELECT DISTINCT lead_sponsor_name AS sponsor_name,
                      lead_agency_class AS agency_class
      FROM clean.trial) s;

ALTER TABLE clean.sponsor ADD PRIMARY KEY (sponsor_name, agency_class);


-- =============================================================================
-- 4. Eligibility (one row per trial)
-- =============================================================================

-- Ages converted to years. A maximum age of 120 years or more (e.g.
-- '200 Years') means "no upper limit" and becomes NULL, like an empty value.
CREATE TABLE clean.eligibility AS
SELECT nct_id,
       coalesce(gender, 'UNKNOWN')      AS sex,
       clean.age_in_years(minimum_age)  AS min_age_years,
       clean.age_in_years(maximum_age)  AS max_age_years,
       healthy_volunteers               AS accepts_healthy_volunteers,
       child,
       adult,
       older_adult
FROM staging.eligibilities;

ALTER TABLE clean.eligibility ADD PRIMARY KEY (nct_id);

INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT nct_id, 'eligibility', 'max_age_years', 'no_upper_limit', max_age_years::text, NULL
FROM clean.eligibility WHERE max_age_years >= 120;

UPDATE clean.eligibility SET max_age_years = NULL WHERE max_age_years >= 120;


-- =============================================================================
-- 5. Design (one row per trial, including the 11 trials without a design)
-- =============================================================================

-- allocation 'NA' (single-arm trial) -> NOT_APPLICABLE; missing values -> UNKNOWN.
-- The masked flags are FALSE when there is no masking.
CREATE TABLE clean.design AS
SELECT t.nct_id,
       CASE WHEN d.allocation = 'NA' THEN 'NOT_APPLICABLE'
            ELSE coalesce(d.allocation, 'UNKNOWN') END         AS allocation,
       coalesce(d.intervention_model, 'UNKNOWN')              AS intervention_model,
       coalesce(d.primary_purpose, 'UNKNOWN')                 AS primary_purpose,
       coalesce(d.masking, 'UNKNOWN')                         AS masking,
       CASE WHEN d.masking = 'NONE' THEN false
            WHEN d.masking IS NOT NULL THEN true END          AS is_blinded,
       CASE WHEN d.masking = 'NONE' THEN false ELSE d.subject_masked END           AS subject_masked,
       CASE WHEN d.masking = 'NONE' THEN false ELSE d.caregiver_masked END         AS caregiver_masked,
       CASE WHEN d.masking = 'NONE' THEN false ELSE d.investigator_masked END      AS investigator_masked,
       CASE WHEN d.masking = 'NONE' THEN false ELSE d.outcomes_assessor_masked END AS outcomes_assessor_masked
FROM staging.trials t
LEFT JOIN staging.designs d ON d.nct_id = t.nct_id;

ALTER TABLE clean.design ADD PRIMARY KEY (nct_id);

INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT t.nct_id, 'design', '*', 'missing_row', NULL, 'UNKNOWN'
FROM staging.trials t
WHERE NOT EXISTS (SELECT 1 FROM staging.designs d WHERE d.nct_id = t.nct_id);


-- =============================================================================
-- 6. Intervention types (one row per trial and type, duplicates removed)
-- =============================================================================

CREATE TABLE clean.trial_intervention_type AS
SELECT DISTINCT nct_id, intervention_type
FROM staging.interventions;

ALTER TABLE clean.trial_intervention_type ADD PRIMARY KEY (nct_id, intervention_type);


-- =============================================================================
-- 7. Countries (one row per trial and country)
-- =============================================================================

-- site_share = share of the trial's sites in the country (sums to 1 per
-- trial); it is the weight of the country bridge. Trials without any site
-- get one 'Unknown' row with weight 1, so that no trial is lost in joins.
CREATE TABLE clean.trial_country AS
WITH named AS (
    SELECT s.nct_id,
           coalesce(m.clean_name, s.country, 'Unknown') AS country,
           sum(s.n_sites)::integer                      AS n_sites
    FROM staging.site_counts s
    LEFT JOIN clean.country_name_map m ON m.raw_name = s.country
    GROUP BY 1, 2
), all_trials AS (
    SELECT nct_id, country, n_sites FROM named
    UNION ALL
    SELECT t.nct_id, 'Unknown', 0
    FROM staging.trials t
    WHERE NOT EXISTS (SELECT 1 FROM named n WHERE n.nct_id = t.nct_id)
)
SELECT nct_id,
       country,
       n_sites,
       CASE WHEN sum(n_sites) OVER w > 0
            THEN n_sites::numeric / sum(n_sites) OVER w
            ELSE 1.0 / count(*) OVER w END AS site_share
FROM all_trials
WINDOW w AS (PARTITION BY nct_id);

ALTER TABLE clean.trial_country ADD PRIMARY KEY (nct_id, country);

INSERT INTO clean.dq_issue (nct_id, table_name, column_name, rule, old_value, new_value)
SELECT s.nct_id, 'trial_country', 'country', 'country_renamed', s.country, m.clean_name
FROM staging.site_counts s
JOIN clean.country_name_map m ON m.raw_name = s.country
UNION ALL
SELECT nct_id, 'trial_country', 'country', 'missing_country', NULL, 'Unknown'
FROM staging.site_counts WHERE country IS NULL
UNION ALL
SELECT t.nct_id, 'trial_country', 'country', 'no_sites', NULL, 'Unknown'
FROM staging.trials t
WHERE NOT EXISTS (SELECT 1 FROM staging.site_counts s WHERE s.nct_id = t.nct_id);


-- =============================================================================
-- 8. Conditions and therapeutic areas
-- =============================================================================

-- Only the MeSH terms assigned to each trial (mesh-list). The ancestor terms
-- (mesh-ancestor) were only needed to define the scope.
CREATE TABLE clean.trial_condition AS
SELECT DISTINCT nct_id, mesh_term
FROM staging.conditions
WHERE mesh_type = 'mesh-list';

ALTER TABLE clean.trial_condition ADD PRIMARY KEY (nct_id, mesh_term);

-- One MeSH category per term. A term can sit in several branches of the
-- MeSH tree; the first disease branch (C.., F03 mental disorders) in
-- alphabetical order is used. Terms missing from the tree extract use
-- clean.mesh_category_fix, or 'UNCLASSIFIED'.
CREATE TABLE clean.mesh_term_category AS
WITH terms AS (
    SELECT DISTINCT mesh_term FROM clean.trial_condition
), tree AS (
    SELECT mesh_term,
           min(tree_number) FILTER (WHERE tree_number ~ '^(C|F03)') AS disease_tree,
           min(tree_number)                                          AS any_tree
    FROM staging.mesh_tree
    GROUP BY mesh_term
)
SELECT t.mesh_term,
       coalesce(tr.disease_tree, tr.any_tree)                            AS tree_number,
       coalesce(left(coalesce(tr.disease_tree, tr.any_tree), 3), f.category_code,
                'UNCLASSIFIED')                                          AS category_code
FROM terms t
LEFT JOIN tree tr ON tr.mesh_term = t.mesh_term
LEFT JOIN clean.mesh_category_fix f ON f.mesh_term = t.mesh_term;

ALTER TABLE clean.mesh_term_category ADD PRIMARY KEY (mesh_term);

ALTER TABLE clean.mesh_term_category ADD COLUMN category_name text;
UPDATE clean.mesh_term_category c
SET category_name = coalesce(
        (SELECT min(m.mesh_term) FROM staging.mesh_tree m WHERE m.tree_number = c.category_code),
        'Unclassified');

-- Therapeutic areas of each trial (already clean; copied so that the
-- warehouse reads only from this schema).
CREATE TABLE clean.trial_area AS
SELECT DISTINCT nct_id, area
FROM staging.scope_trial_area;

ALTER TABLE clean.trial_area ADD PRIMARY KEY (nct_id, area);


-- =============================================================================
-- 9. Summary
-- =============================================================================

ANALYZE clean.trial, clean.sponsor, clean.eligibility, clean.design,
        clean.trial_intervention_type, clean.trial_country,
        clean.trial_condition, clean.mesh_term_category, clean.trial_area;

SELECT table_name, column_name, rule, count(*) AS n_values_changed
FROM clean.dq_issue
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- =============================================================================
-- 01_fact_trial.sql
-- fact_trial: accumulating snapshot, one row per trial (118,940).
--
-- Like an order in Kimball's accumulating snapshot, a trial goes through
-- milestones (registration, start, primary completion, completion, results
-- posted); each has its own date key, a role of dim_date. Row 0 of dim_date
-- ("No date") is used while a milestone has not happened or is missing.
--
-- Measures (one row per trial, so additive across every dimension of the
-- star; through the country, condition and area bridges, use the weights to
-- keep the real totals):
--   trial_count               1 per trial
--   n_sites                   number of sites (hospitals, clinics) listed
--   participants_actual       participants enrolled (finished trials)
--   participants_anticipated  participants planned (ongoing trials)
--   has_results               1 if results were posted, else 0
--   duration_months           start to completion, both actual (else NULL)
--   months_to_results         primary completion to results submission
-- duration_months and months_to_results are summed only to compute averages
-- (sum / number of trials with a value).
--
-- nct_id (ClinicalTrials.gov identifier) is a degenerate dimension.
-- Areas, countries and conditions are reached through group keys and bridges.
-- =============================================================================

DROP TABLE IF EXISTS dw.fact_trial CASCADE;

-- Date key of a date (yyyymmdd), or 0 if the date is missing.
CREATE OR REPLACE FUNCTION clean.date_key(d date) RETURNS integer
LANGUAGE sql IMMUTABLE AS $$
    SELECT coalesce(to_char(d, 'YYYYMMDD')::integer, 0)
$$;

CREATE TABLE dw.fact_trial (
    nct_id                      varchar  NOT NULL,     -- degenerate dimension

    registration_date_key       integer  NOT NULL,
    start_date_key              integer  NOT NULL,
    primary_completion_date_key integer  NOT NULL,
    completion_date_key         integer  NOT NULL,
    results_posted_date_key     integer  NOT NULL,

    area_group_key              smallint NOT NULL,
    phase_key                   smallint NOT NULL,
    sponsor_key                 integer  NOT NULL,
    status_key                  smallint NOT NULL,
    design_key                  smallint NOT NULL,
    population_key              smallint NOT NULL,
    intervention_profile_key    smallint NOT NULL,
    country_group_key           integer  NOT NULL,     -- -> bridge_country_group
    condition_group_key         integer  NOT NULL,     -- -> bridge_condition_group
    audit_key                   smallint NOT NULL,

    trial_count                 smallint NOT NULL,
    n_sites                     integer  NOT NULL,
    participants_actual         integer,
    participants_anticipated    integer,
    has_results                 smallint NOT NULL,
    duration_months             numeric(6,1),
    months_to_results           numeric(6,1)
);

INSERT INTO dw.fact_trial
SELECT t.nct_id,
       clean.date_key(t.study_first_submitted_date),
       clean.date_key(t.start_date),
       clean.date_key(t.primary_completion_date),
       clean.date_key(t.completion_date),
       clean.date_key(t.results_first_posted_date),
       ka.area_group_key,
       p.phase_key,
       s.sponsor_key,
       ks.status_key,
       kd.design_key,
       kp.population_key,
       ki.intervention_profile_key,
       kc.country_group_key,
       kn.condition_group_key,
       au.audit_key,
       1,
       t.n_sites,
       t.participants_actual,
       t.participants_anticipated,
       t.has_results::integer,
       t.duration_months,
       t.months_to_results
FROM clean.trial t
JOIN dw.dim_phase p   ON p.phase_code = t.phase
JOIN dw.dim_sponsor s ON s.sponsor_name = t.lead_sponsor_name AND s.agency_class = t.lead_agency_class
JOIN clean.key_area_group           ka USING (nct_id)
JOIN clean.key_trial_status         ks USING (nct_id)
JOIN clean.key_design               kd USING (nct_id)
JOIN clean.key_population           kp USING (nct_id)
JOIN clean.key_intervention_profile ki USING (nct_id)
JOIN clean.key_country_group        kc USING (nct_id)
JOIN clean.key_condition_group      kn USING (nct_id)
JOIN clean.key_audit                au USING (nct_id);

-- Keys and constraints are added after loading: checking them once for the
-- whole table is much faster than row by row during the insert.
ALTER TABLE dw.fact_trial
    ADD PRIMARY KEY (nct_id),
    ADD FOREIGN KEY (registration_date_key)       REFERENCES dw.dim_date,
    ADD FOREIGN KEY (start_date_key)              REFERENCES dw.dim_date,
    ADD FOREIGN KEY (primary_completion_date_key) REFERENCES dw.dim_date,
    ADD FOREIGN KEY (completion_date_key)         REFERENCES dw.dim_date,
    ADD FOREIGN KEY (results_posted_date_key)     REFERENCES dw.dim_date,
    ADD FOREIGN KEY (area_group_key)              REFERENCES dw.dim_therapeutic_area,
    ADD FOREIGN KEY (phase_key)                   REFERENCES dw.dim_phase,
    ADD FOREIGN KEY (sponsor_key)                 REFERENCES dw.dim_sponsor,
    ADD FOREIGN KEY (status_key)                  REFERENCES dw.dim_trial_status,
    ADD FOREIGN KEY (design_key)                  REFERENCES dw.dim_design,
    ADD FOREIGN KEY (population_key)              REFERENCES dw.dim_population,
    ADD FOREIGN KEY (intervention_profile_key)    REFERENCES dw.dim_intervention_profile,
    ADD FOREIGN KEY (audit_key)                   REFERENCES dw.dim_audit;

CREATE INDEX ON dw.fact_trial (start_date_key);
CREATE INDEX ON dw.fact_trial (country_group_key);
CREATE INDEX ON dw.fact_trial (condition_group_key);

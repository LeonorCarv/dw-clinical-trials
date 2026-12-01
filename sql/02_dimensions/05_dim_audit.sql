-- =============================================================================
-- 05_dim_audit.sql
-- Audit dimension (conformed), shared by the three fact tables.
-- Tells where each fact row comes from (ETL run, AACT snapshot) and its data
-- quality: values as in the source, values changed by the cleaning rules
-- (details in clean.dq_issue), or a row derived from several trials.
--
--   clean.key_audit  audit row of each trial (used to load fact_trial)
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_audit CASCADE;
DROP TABLE IF EXISTS clean.key_audit;

CREATE TABLE dw.dim_audit (
    audit_key            smallint PRIMARY KEY,
    etl_run_id           integer NOT NULL,
    etl_run_timestamp    timestamp NOT NULL,
    etl_script           text NOT NULL,
    source_name          text NOT NULL,
    source_snapshot_date date NOT NULL,
    data_quality         text NOT NULL,
    data_quality_detail  text NOT NULL
);

INSERT INTO dw.dim_audit
SELECT q.audit_key, r.run_id, r.run_timestamp, r.script_name,
       'AACT (ClinicalTrials.gov)', r.source_snapshot_date,
       q.data_quality, q.data_quality_detail
FROM clean.etl_run r
CROSS JOIN (VALUES
    (1, 'As in source', 'No value of the trial was changed by the cleaning rules'),
    (2, 'Corrected',    'At least one value of the trial was corrected or completed (see clean.dq_issue)'),
    (3, 'Derived',      'Row computed from several trials (periodic snapshot or aggregate)')
) AS q(audit_key, data_quality, data_quality_detail);

CREATE TABLE clean.key_audit AS
SELECT t.nct_id,
       CASE WHEN EXISTS (SELECT 1 FROM clean.dq_issue i WHERE i.nct_id = t.nct_id)
            THEN 2 ELSE 1 END::smallint AS audit_key
FROM clean.trial t;

ALTER TABLE clean.key_audit ADD PRIMARY KEY (nct_id);

-- =============================================================================
-- 03_dim_phase.sql
-- Phase (conformed), shared by the three fact tables.
-- phase_stage groups the combined phases with the higher one
-- (phase 1/2 -> phase 2, phase 2/3 -> phase 3), as usual in drug development
-- statistics. Trials that are not drug trials have no phase (Not applicable).
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_phase CASCADE;

CREATE TABLE dw.dim_phase (
    phase_key     smallint PRIMARY KEY,
    phase_code    text NOT NULL UNIQUE,   -- value in clean.trial
    phase         text NOT NULL,
    phase_stage   text NOT NULL,
    phase_order   smallint NOT NULL,      -- to sort the phases in reports
    is_drug_phase boolean NOT NULL
);

INSERT INTO dw.dim_phase VALUES
    (1, 'EARLY_PHASE1',   'Early phase 1',  'Phase 1',        1, true),
    (2, 'PHASE1',         'Phase 1',        'Phase 1',        2, true),
    (3, 'PHASE1/PHASE2',  'Phase 1/2',      'Phase 2',        3, true),
    (4, 'PHASE2',         'Phase 2',        'Phase 2',        4, true),
    (5, 'PHASE2/PHASE3',  'Phase 2/3',      'Phase 3',        5, true),
    (6, 'PHASE3',         'Phase 3',        'Phase 3',        6, true),
    (7, 'PHASE4',         'Phase 4',        'Phase 4',        7, true),
    (8, 'NOT_APPLICABLE', 'Not applicable', 'Not applicable', 8, false),
    (9, 'UNKNOWN',        'Unknown',        'Unknown',        9, false);

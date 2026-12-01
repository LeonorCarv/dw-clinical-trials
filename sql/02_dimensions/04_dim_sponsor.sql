-- =============================================================================
-- 04_dim_sponsor.sql
-- dim_sponsor_type (conformed, shared by the three fact tables) and
-- dim_sponsor (fact_trial only: the lead sponsor of each trial).
--
-- dim_sponsor_type is a shrunken rollup of dim_sponsor: it holds only the
-- sponsor type attributes, with the same values, so results by sponsor type
-- from fact_trial (through dim_sponsor) and from the other two fact tables
-- (directly) can be compared.
-- =============================================================================

DROP TABLE IF EXISTS dw.dim_sponsor, dw.dim_sponsor_type CASCADE;

-- One row per agency class of ClinicalTrials.gov.
CREATE TABLE dw.dim_sponsor_type (
    sponsor_type_key smallint PRIMARY KEY,
    agency_class     text NOT NULL UNIQUE,   -- value in clean.trial / clean.sponsor
    sponsor_type     text NOT NULL,
    sector           text NOT NULL
);

INSERT INTO dw.dim_sponsor_type VALUES
    (1, 'INDUSTRY',  'Industry',                   'Industry'),
    (2, 'NIH',       'US National Institutes of Health', 'Government'),
    (3, 'FED',       'Other US federal agency',    'Government'),
    (4, 'OTHER_GOV', 'Other government',           'Government'),
    (5, 'OTHER',     'Academic and other',         'Academic and non-profit'),
    (6, 'NETWORK',   'Research network',           'Academic and non-profit'),
    (7, 'INDIV',     'Individual',                 'Academic and non-profit'),
    (8, 'UNKNOWN',   'Unknown',                    'Unknown');

-- One row per lead sponsor (name + agency class).
CREATE TABLE dw.dim_sponsor (
    sponsor_key      integer PRIMARY KEY,
    sponsor_name     text NOT NULL,
    sponsor_group    text NOT NULL,          -- parent company (industry) or the name itself
    agency_class     text NOT NULL,
    sponsor_type     text NOT NULL,
    sector           text NOT NULL,
    sponsor_type_key smallint NOT NULL REFERENCES dw.dim_sponsor_type,  -- rollup
    UNIQUE (sponsor_name, agency_class)
);

INSERT INTO dw.dim_sponsor
SELECT row_number() OVER (ORDER BY s.sponsor_name, s.agency_class),
       s.sponsor_name,
       s.sponsor_group,
       s.agency_class,
       t.sponsor_type,
       t.sector,
       t.sponsor_type_key
FROM clean.sponsor s
JOIN dw.dim_sponsor_type t USING (agency_class);

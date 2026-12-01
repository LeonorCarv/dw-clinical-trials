-- =============================================================================
-- 02_dim_therapeutic_area.sql
-- Therapeutic area (conformed), shared by the three fact tables.
--
-- A trial can belong to more than one of the four areas (13,673 trials do).
-- The fact tables point to an area GROUP (the combination of areas of the
-- trial, e.g. 'Cardiovascular + Neurology'), so each trial is counted once.
-- To analyse by single area, go through bridge_area_group:
--   weighted (x weight)   -> totals are not double counted
--   unweighted            -> trials of each area (a trial counts in every area)
--
--   dim_therapeutic_area  1 row per area group (15)
--   bridge_area_group     area group -> area, weight = 1 / number of areas
--   dim_area              the 4 areas
--   clean.key_area_group  area group of each trial (used to load the facts)
-- =============================================================================

DROP TABLE IF EXISTS dw.bridge_area_group, dw.dim_therapeutic_area, dw.dim_area CASCADE;
DROP TABLE IF EXISTS clean.key_area_group;

CREATE TABLE dw.dim_area (
    area_key  smallint PRIMARY KEY,
    area_name text NOT NULL UNIQUE,
    mesh_term text NOT NULL            -- MeSH term used to define the scope
);

INSERT INTO dw.dim_area VALUES
    (1, 'Cardiovascular',      'Cardiovascular Diseases'),
    (2, 'Infectious diseases', 'Infections'),
    (3, 'Neurology',           'Nervous System Diseases'),
    (4, 'Oncology',            'Neoplasms');

-- Area group of each trial: its areas in alphabetical order.
DROP TABLE IF EXISTS tmp_trial_area_group;
CREATE TEMP TABLE tmp_trial_area_group AS
SELECT nct_id,
       string_agg(area, ' + ' ORDER BY area) AS area_group_name,
       count(*)                              AS n_areas
FROM clean.trial_area
GROUP BY nct_id;

CREATE TABLE dw.dim_therapeutic_area (
    area_group_key     smallint PRIMARY KEY,
    area_group_name    text NOT NULL UNIQUE,
    n_areas            smallint NOT NULL,
    is_multi_area      boolean NOT NULL,
    has_cardiovascular boolean NOT NULL,
    has_infectious     boolean NOT NULL,
    has_neurology      boolean NOT NULL,
    has_oncology       boolean NOT NULL
);

INSERT INTO dw.dim_therapeutic_area
SELECT row_number() OVER (ORDER BY n_areas, area_group_name),
       area_group_name,
       n_areas,
       n_areas > 1,
       area_group_name LIKE '%Cardiovascular%',
       area_group_name LIKE '%Infectious diseases%',
       area_group_name LIKE '%Neurology%',
       area_group_name LIKE '%Oncology%'
FROM (SELECT DISTINCT area_group_name, n_areas FROM tmp_trial_area_group) g;

CREATE TABLE dw.bridge_area_group (
    area_group_key smallint REFERENCES dw.dim_therapeutic_area,
    area_key       smallint REFERENCES dw.dim_area,
    weight         numeric NOT NULL,   -- 1 / number of areas of the group
    PRIMARY KEY (area_group_key, area_key)
);

INSERT INTO dw.bridge_area_group
SELECT g.area_group_key, a.area_key, 1.0 / g.n_areas
FROM dw.dim_therapeutic_area g
JOIN dw.dim_area a ON g.area_group_name LIKE '%' || a.area_name || '%';

CREATE TABLE clean.key_area_group AS
SELECT t.nct_id, g.area_group_key
FROM tmp_trial_area_group t
JOIN dw.dim_therapeutic_area g USING (area_group_name);

ALTER TABLE clean.key_area_group ADD PRIMARY KEY (nct_id);

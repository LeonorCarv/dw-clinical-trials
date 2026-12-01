-- =============================================================================
-- 07_dim_condition.sql
-- Condition (fact_trial only): the MeSH terms of the diseases studied.
--
-- A trial usually studies several conditions. fact_trial points to a
-- condition GROUP (the set of terms of the trial); bridge_condition_group
-- links each group to its terms with weight = 1 / number of terms:
--   weighted (x weight)  -> totals are not double counted
--   unweighted           -> trials that study each condition
--
--   dim_condition              1 row per MeSH term, with its MeSH category
--   bridge_condition_group     condition group -> condition
--   clean.key_condition_group  condition group of each trial (used to load the facts)
-- =============================================================================

DROP TABLE IF EXISTS dw.bridge_condition_group, dw.dim_condition CASCADE;
DROP TABLE IF EXISTS clean.key_condition_group;

CREATE TABLE dw.dim_condition (
    condition_key      integer PRIMARY KEY,
    mesh_term          text NOT NULL UNIQUE,
    mesh_tree_number   text,            -- position in the MeSH tree (first disease branch)
    mesh_category_code text NOT NULL,   -- e.g. C04
    mesh_category      text NOT NULL    -- e.g. Neoplasms
);

INSERT INTO dw.dim_condition
SELECT row_number() OVER (ORDER BY mesh_term),
       mesh_term, tree_number, category_code, category_name
FROM clean.mesh_term_category;

-- Two trials share a group when they have exactly the same terms.
DROP TABLE IF EXISTS tmp_condition_group;
CREATE TEMP TABLE tmp_condition_group AS
SELECT tc.nct_id,
       string_agg(c.condition_key::text, ',' ORDER BY c.condition_key) AS signature
FROM clean.trial_condition tc
JOIN dw.dim_condition c USING (mesh_term)
GROUP BY tc.nct_id;

CREATE TABLE clean.key_condition_group AS
SELECT t.nct_id, g.condition_group_key
FROM tmp_condition_group t
JOIN (SELECT signature, row_number() OVER (ORDER BY signature)::integer AS condition_group_key
      FROM (SELECT DISTINCT signature FROM tmp_condition_group) s) g USING (signature);

ALTER TABLE clean.key_condition_group ADD PRIMARY KEY (nct_id);

CREATE TABLE dw.bridge_condition_group (
    condition_group_key integer,
    condition_key       integer REFERENCES dw.dim_condition,
    weight              numeric NOT NULL,   -- 1 / number of conditions of the group
    PRIMARY KEY (condition_group_key, condition_key)
);

INSERT INTO dw.bridge_condition_group
SELECT k.condition_group_key, c.condition_key,
       1.0 / count(*) OVER (PARTITION BY k.condition_group_key)
FROM (SELECT DISTINCT ON (condition_group_key) condition_group_key, nct_id
      FROM clean.key_condition_group
      ORDER BY condition_group_key, nct_id) k
JOIN clean.trial_condition tc USING (nct_id)
JOIN dw.dim_condition c USING (mesh_term);

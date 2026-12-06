-- Consulta exploratoria 02: Volumes de dados do extrato do projeto
-- Fonte: staging (extrato AACT, 2026-11-22)
-- Objetivo: descrever a quantidade de dados de origem carregados localmente
-- Todos os dados de staging ja pertencem ao ambito definido no projeto
-- Esta versao funciona sem o esquema operacional ctgov

--  * 'site_count_rows' conta linhas ensaio-pais, NAO centros individuais
--  * 'facilities (sum n_sites)' conta os centros atraves de SUM(n_sites)
--  * 'trials with results' conta ensaios com were_results_reported = true
--  * Um ensaio pode ter varias condicoes, intervencoes e patrocinadores

SELECT 'scope_trials' AS tipo_registo, COUNT(*) AS quantidade
FROM staging.scope_trials
UNION ALL
SELECT 'trials in multiple areas', COUNT(*)
FROM (
    SELECT nct_id
    FROM staging.scope_trial_area
    GROUP BY nct_id
    HAVING COUNT(DISTINCT area) > 1
) AS multi_area
UNION ALL
SELECT 'scope_trial_area (trial-area pairs)', COUNT(*)
FROM staging.scope_trial_area
UNION ALL
SELECT 'trials (staging)', COUNT(*)
FROM staging.trials
UNION ALL
SELECT 'sponsors', COUNT(*)
FROM staging.sponsors
UNION ALL
SELECT 'conditions', COUNT(*)
FROM staging.conditions
UNION ALL
SELECT 'interventions', COUNT(*)
FROM staging.interventions
UNION ALL
SELECT 'countries (trial-country rows)', COUNT(*)
FROM staging.countries
UNION ALL
SELECT 'site_count_rows (trial-country)', COUNT(*)
FROM staging.site_counts
UNION ALL
SELECT 'facilities (sum n_sites)', COALESCE(SUM(n_sites), 0)::bigint
FROM staging.site_counts
UNION ALL
SELECT 'adverse_events', COUNT(*)
FROM staging.adverse_events
UNION ALL
SELECT 'result_groups', COUNT(*)
FROM staging.result_groups
UNION ALL
SELECT 'trials with results', COUNT(*)
FROM staging.trials
WHERE were_results_reported IS TRUE;

-- Consulta exploratoria 01: Distribuicao do ambito por area terapeutica
-- Fonte: staging.scope_trial_area (extrato AACT, 2026-11-22)
-- Objetivo: contar os ensaios em cada uma das quatro areas selecionadas

-- um mesmo ensaio pode pertencer a varias areas. Por isso, a soma das contagens por area pode ultrapassar o total de ensaios distintos.
-- Esta versao funciona na base local 'aact', sem o esquema operacional ctgov

SELECT
    sta.area AS area_terapeutica,
    COUNT(DISTINCT sta.nct_id) AS n_ensaios
FROM staging.scope_trial_area AS sta
JOIN staging.scope_trials AS st
    ON st.nct_id = sta.nct_id
GROUP BY sta.area
ORDER BY n_ensaios DESC, sta.area;

-- Verificacao: todas as 118 940 trials do ambito devem ter pelo menos uma area.
-- As associacoes ensaio-area sao 132 980 (maiores que as trials distintas).
SELECT
    (SELECT COUNT(*) FROM staging.scope_trials) AS total_ensaios_ambito,
    COUNT(DISTINCT sta.nct_id) AS ensaios_com_area,
    COUNT(*) AS associacoes_ensaio_area,
    COUNT(DISTINCT sta.area) AS areas_distintas,
    COUNT(DISTINCT sta.nct_id) =
        (SELECT COUNT(*) FROM staging.scope_trials) AS cobertura_ok
FROM staging.scope_trial_area AS sta;

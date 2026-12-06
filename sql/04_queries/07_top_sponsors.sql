-- Consulta 07: Quais sao os cinco maiores grupos de patrocinadores em cada setor?
-- Utilidade: identificar as organizacoes que patrocinam mais ensaios clinicos dentro do ambito selecionado (ensaios iniciados entre 2012 e 2024)
-- Fonte: DW (fact_trial e dim_sponsor)
-- Tecnicas: GROUP BY, ROW_NUMBER(), RANK(), PARTITION BY e percentagens
--
-- Usamos sponsor_group para agregar nomes de empresas pertencentes ao mesmo grupo; para os restantes patrocinadores, o grupo corresponde ao seu nome
-- Contamos apenas o patrocinador principal (lead sponsor) de cada ensaio

WITH ensaios_por_organizacao AS (
    SELECT
        s.sector AS setor_patrocinador,
        s.sponsor_group AS organizacao,
        SUM(f.trial_count)::bigint AS n_ensaios
    FROM dw.fact_trial AS f
    JOIN dw.dim_sponsor AS s
      ON s.sponsor_key = f.sponsor_key
    GROUP BY s.sector, s.sponsor_group
),
ranking AS (
    SELECT
        setor_patrocinador,
        organizacao,
        n_ensaios,
        ROW_NUMBER() OVER (
            PARTITION BY setor_patrocinador
            ORDER BY n_ensaios DESC, organizacao
        ) AS posicao,
        RANK() OVER (
            PARTITION BY setor_patrocinador
            ORDER BY n_ensaios DESC
        ) AS posicao_com_empates,
        ROUND(
            100.0 * n_ensaios
            / NULLIF(SUM(n_ensaios) OVER (PARTITION BY setor_patrocinador), 0),
            1
        ) AS percentagem_do_setor
    FROM ensaios_por_organizacao
)
SELECT
    setor_patrocinador,
    posicao,
    posicao_com_empates,
    organizacao,
    n_ensaios,
    percentagem_do_setor
FROM ranking
WHERE posicao <= 5
ORDER BY setor_patrocinador, posicao;


-- Verificacao: cada ensaio tem exatamente um patrocinador principal.
-- A soma por organizacao deve coincidir com o total de fact_trial (118940).
WITH por_organizacao AS (
    SELECT
        s.sector,
        s.sponsor_group,
        SUM(f.trial_count)::bigint AS n_ensaios
    FROM dw.fact_trial f
    JOIN dw.dim_sponsor s ON s.sponsor_key = f.sponsor_key
    GROUP BY s.sector, s.sponsor_group
)
SELECT
    (SELECT SUM(n_ensaios) FROM por_organizacao) AS total_por_organizacao,
    (SELECT SUM(trial_count) FROM dw.fact_trial) AS total_dw,
    (SELECT SUM(n_ensaios) FROM por_organizacao)
      = (SELECT SUM(trial_count) FROM dw.fact_trial) AS ok;

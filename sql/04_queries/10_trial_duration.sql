-- Consulta 10: Quanto duram, em media, os ensaios clinicos por fase e setor?
-- Utilidade: comparar a duracao observada entre grupos de ensaios e ajudar ao planeamento de recursos e ao acompanhamento da investigacao
-- Fonte: DW (agg_trials_year + dimensoes conformadas)
-- Tecnicas: GROUPING SETS, GROUPING, SUM, NULLIF e media ponderada correta

--   - Coortes iniciadas entre 2012 e 2021, para reduzir a influencia dos ensaios iniciados mais recentemente.
--   - Duracao = inicio a conclusao final, em meses aproximados (dias / 30.4375)
--   - So ha duracao quando ambas as datas sao ACTUAL (e nao WITHDRAWN)
--     Isto inclui ensaios com outros estados para alem de COMPLETED, caso existam datas reais; nao confundir com a medida n_completed
--   - A media e soma das duracoes / numero de ensaios com duracao conhecida
--     NUNCA calcular media simples das medias dos grupos.
--   - Comparacoes entre setores/fases sao descritivas, nao causais; as duracoes em falta e os diferentes tipos de ensaios podem enviesar

SELECT
    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'Todas as fases'
        ELSE p.phase
    END AS fase_clinica,
    CASE
        WHEN GROUPING(s.sector) = 1 THEN 'Todos os setores'
        ELSE s.sector
    END AS setor_patrocinador,
    SUM(a.n_trials)::bigint AS ensaios_total,
    SUM(a.n_with_duration)::bigint AS ensaios_com_duracao,
    ROUND(
        100.0 * SUM(a.n_with_duration) / NULLIF(SUM(a.n_trials), 0),
        1
    ) AS percentagem_com_duracao,
    ROUND(
        SUM(a.sum_duration_months) / NULLIF(SUM(a.n_with_duration), 0),
        1
    ) AS duracao_media_meses,
    CASE
        WHEN GROUPING(p.phase) = 1 AND GROUPING(s.sector) = 1
            THEN 'TOTAL GERAL'
        WHEN GROUPING(p.phase) = 1
            THEN 'TOTAL DO SETOR'
        WHEN GROUPING(s.sector) = 1
            THEN 'TOTAL DA FASE'
        ELSE 'FASE E SETOR'
    END AS tipo_linha
FROM dw.agg_trials_year AS a
JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
JOIN dw.dim_sponsor_type AS s
    ON s.sponsor_type_key = a.sponsor_type_key
WHERE y.year BETWEEN 2012 AND 2021
GROUP BY GROUPING SETS (
    (p.phase, s.sector),
    (p.phase),
    (s.sector),
    ()
)
HAVING SUM(a.n_with_duration) > 0
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;



-- Verificacao independente: somas e contagens na tabela agregada devem ser iguais aos valores calculados a partir de fact_trial para 2012-2021
WITH agregado AS (
    SELECT
        SUM(a.sum_duration_months) AS soma_duracoes_agg,
        SUM(a.n_with_duration)::bigint AS com_duracao_agg
    FROM dw.agg_trials_year a
    JOIN dw.dim_year y ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2021
),
detalhe AS (
    SELECT
        SUM(f.duration_months) AS soma_duracoes_fact,
        COUNT(f.duration_months)::bigint AS com_duracao_fact
    FROM dw.fact_trial f
    JOIN dw.dim_date d ON d.date_key = f.start_date_key
    WHERE d.year BETWEEN 2012 AND 2021
)
SELECT
    a.com_duracao_agg,
    d.com_duracao_fact,
    a.com_duracao_agg = d.com_duracao_fact AS contagem_ok,
    a.soma_duracoes_agg,
    d.soma_duracoes_fact,
    a.soma_duracoes_agg IS NOT DISTINCT FROM d.soma_duracoes_fact AS soma_ok,
    ROUND(a.soma_duracoes_agg / NULLIF(a.com_duracao_agg, 0), 1)
        AS media_global_meses
FROM agregado a
CROSS JOIN detalhe d;

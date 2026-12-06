-- Consulta 09: Entre os ensaios concluidos, que percentagem tem resultados reportados no ClinicalTrials.gov, por fase clinica e setor do patrocinador?
-- Utilidade: acompanhar a disponibilizacao de resultados e identificar  diferencas entre grupos que merecem analise adicional
-- Fonte: DW (agg_trials_year + dimensoes conformadas)
-- Tecnicas: GROUPING SETS, GROUPING, SUM, taxa calculada com denominador correto

--   - Denominador: ensaios cujo estado no snapshot e 'COMPLETED'
--   - Numerador: desses ensaios, os que tem has_results = 1
--   - Os resultados sao os reportados no ClinicalTrials.gov; isto nao corresponde necessariamente a artigos cientificos publicados
--   - Usamos coortes com ano de inicio de 2012 a 2021 para reduzir o efeito de ensaios muito recentes; ainda assim os tempos de seguimento e as
--     obrigacoes de reporte diferem, logo nao e uma comparacao causal
--   - Cada taxa e calculada por soma de numeradores / soma de denominadores,
--     nunca pela media simples de taxas de grupos.

SELECT
    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'Todas as fases'
        ELSE p.phase
    END AS fase_clinica,
    CASE
        WHEN GROUPING(s.sector) = 1 THEN 'Todos os setores'
        ELSE s.sector
    END AS setor_patrocinador,
    SUM(a.n_completed)::bigint AS ensaios_concluidos,
    SUM(a.n_completed_with_results)::bigint AS concluidos_com_resultados,
    ROUND(
        100.0 * SUM(a.n_completed_with_results)
        / NULLIF(SUM(a.n_completed), 0),
        1
    ) AS taxa_reporte_percentual,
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
    (p.phase, s.sector), -- detalhe por fase + setor
    (p.phase),           -- total de cada fase
    (s.sector),          -- total de cada setor
    ()                   -- total geral
)
HAVING SUM(a.n_completed) > 0
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;


-- Verificacao independente: comparar os dois totais do agregado anual com contagens feitas diretamente na tabela de factos detalhada, para 2012-2021
WITH agregado AS (
    SELECT
        SUM(a.n_completed)::bigint AS concluidos_agg,
        SUM(a.n_completed_with_results)::bigint AS resultados_agg
    FROM dw.agg_trials_year AS a
    JOIN dw.dim_year AS y ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2021
),
detalhe AS (
    SELECT
        COUNT(*) FILTER (
            WHERE st.status_code = 'COMPLETED'
        )::bigint AS concluidos_fact,
        COUNT(*) FILTER (
            WHERE st.status_code = 'COMPLETED' AND f.has_results = 1
        )::bigint AS resultados_fact
    FROM dw.fact_trial AS f
    JOIN dw.dim_date AS d ON d.date_key = f.start_date_key
    JOIN dw.dim_trial_status AS st ON st.status_key = f.status_key
    WHERE d.year BETWEEN 2012 AND 2021
)
SELECT
    a.concluidos_agg,
    d.concluidos_fact,
    a.concluidos_agg = d.concluidos_fact AS concluidos_ok,
    a.resultados_agg,
    d.resultados_fact,
    a.resultados_agg = d.resultados_fact AS resultados_ok
FROM agregado AS a
CROSS JOIN detalhe AS d;

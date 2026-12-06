-- Consulta 04: Como se distribuem os ensaios por fase e setor do patrocinador?
-- Utilidade: comparar a atividade da industria, governo e setor academico
-- Fonte: DW (agregado anual), nao tabelas operacionais da AACT
-- Tecnicas: GROUP BY CUBE, GROUPING, SUM e JOIN
-- O setor corresponde ao patrocinador PRINCIPAL (lead sponsor)
-- Cada ensaio tem uma fase e um tipo de patrocinador principal, pelo que os totais desta consulta nao duplicam ensaios

SELECT
    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'Todas as fases'
        ELSE p.phase
    END AS fase_clinica,
    CASE
        WHEN GROUPING(s.sector) = 1 THEN 'Todos os setores'
        ELSE s.sector
    END AS setor_patrocinador,
    SUM(a.n_trials) AS n_ensaios,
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
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
JOIN dw.dim_sponsor_type AS s
    ON s.sponsor_type_key = a.sponsor_type_key
GROUP BY CUBE (p.phase, s.sector)
ORDER BY
    GROUPING(p.phase),
    MIN(p.phase_order),
    GROUPING(s.sector),
    s.sector NULLS LAST;


-- Verificacao: a linha 'TOTAL GERAL' deve mostrar 118940 ensaios
SELECT SUM(n_trials) AS total_ensaios_esperado
FROM dw.agg_trials_year;
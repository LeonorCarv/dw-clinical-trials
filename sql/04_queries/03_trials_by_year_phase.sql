-- Consulta 03: Como evoluiu o numero de ensaios iniciados por ano e fase?
-- Fonte: DW ja construido (nao a staging)
-- Medida: SUM(n_trials); cada ensaio pertence a uma unica fase clinica
-- Tecnicas: JOIN, GROUP BY ROLLUP, GROUPING, SUM
-- Inclui 'Not applicable' e 'Unknown' para nao excluir ensaios

SELECT
    CASE
        WHEN GROUPING(y.year) = 1 THEN 'Todos os anos'
        ELSE y.year::text
    END AS ano_inicio,

    CASE
        WHEN GROUPING(p.phase) = 1 THEN 'Todas as fases'
        ELSE p.phase
    END AS fase_clinica,

    SUM(a.n_trials) AS n_ensaios,

    CASE
        WHEN GROUPING(y.year) = 1 THEN 'TOTAL GERAL'
        WHEN GROUPING(p.phase) = 1 THEN 'TOTAL DO ANO'
        ELSE 'ANO E FASE'
    END AS tipo_linha

FROM dw.agg_trials_year AS a

JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key

JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key

WHERE y.year BETWEEN 2012 AND 2024

GROUP BY ROLLUP (y.year, p.phase)

ORDER BY
    GROUPING(y.year),
    y.year NULLS LAST,
    GROUPING(p.phase),
    MIN(p.phase_order);


-- Verificacao independente: o total geral deve ser 118940
SELECT SUM(n_trials) AS total_ensaios_esperado
FROM dw.agg_trials_year;
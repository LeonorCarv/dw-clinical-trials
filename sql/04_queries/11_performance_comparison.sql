-- Consulta 11: Comparacao de desempenho — fact_trial vs agg_trials_year
-- Pergunta: obter o numero de ensaios iniciados por ano e fase clinica (2012-2024). Qual das duas fontes executa mais rapidamente?
-- Objetivo: demonstrar a utilidade de uma tabela de factos pre-agregada, validando que o resultado e igual ao obtido da tabela detalhada
--
-- Como ler EXPLAIN ANALYZE:
--   - "Execution Time" = tempo gasto a executar a consulta, em ms
--   - "Seq Scan" / "Index Scan" = como se leram os dados
--   - "actual rows" = quantas linhas passaram por cada operacao
--   - "Buffers" = paginas de dados lidas/acessadas
--
--  EXPLAIN ANALYZE executa a consulta, mas mostra o plano e os tempos e NAO a tabela de resultados. A verificacao final compara os valores.
--          Tempos variam com cache, hardware e carga do PostgreSQL. Repetir
--          as execucoes, se for preciso reportar uma comparacao rigorosa

-- A) CALCULO NA TABELA DETALHADA (118 940 ensaios)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    d.year AS ano_inicio,
    p.phase AS fase_clinica,
    SUM(f.trial_count)::bigint AS n_ensaios
FROM dw.fact_trial AS f
JOIN dw.dim_date AS d
    ON d.date_key = f.start_date_key
JOIN dw.dim_phase AS p
    ON p.phase_key = f.phase_key
WHERE d.year BETWEEN 2012 AND 2024
GROUP BY d.year, p.phase
ORDER BY d.year, p.phase;

-- B) MESMO CALCULO NA TABELA PRE-AGREGADA (3 405 linhas)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    y.year AS ano_inicio,
    p.phase AS fase_clinica,
    SUM(a.n_trials)::bigint AS n_ensaios
FROM dw.agg_trials_year AS a
JOIN dw.dim_year AS y
    ON y.year_key = a.start_year_key
JOIN dw.dim_phase AS p
    ON p.phase_key = a.phase_key
WHERE y.year BETWEEN 2012 AND 2024
GROUP BY y.year, p.phase
ORDER BY y.year, p.phase;

-- C) VERIFICACAO: as contagens por ANO e FASE devem ser identicas
-- Esta comparacao e feita por chaves, para evitar diferencas de etiquetas
WITH detalhe AS (
    SELECT
        d.year AS ano,
        f.phase_key,
        SUM(f.trial_count)::bigint AS n_ensaios
    FROM dw.fact_trial AS f
    JOIN dw.dim_date AS d
        ON d.date_key = f.start_date_key
    WHERE d.year BETWEEN 2012 AND 2024
    GROUP BY d.year, f.phase_key
),
agregado AS (
    SELECT
        y.year AS ano,
        a.phase_key,
        SUM(a.n_trials)::bigint AS n_ensaios
    FROM dw.agg_trials_year AS a
    JOIN dw.dim_year AS y
        ON y.year_key = a.start_year_key
    WHERE y.year BETWEEN 2012 AND 2024
    GROUP BY y.year, a.phase_key
),
diferencas AS (
    SELECT
        COALESCE(d.ano, a.ano) AS ano,
        COALESCE(d.phase_key, a.phase_key) AS phase_key,
        d.n_ensaios AS n_detalhe,
        a.n_ensaios AS n_agregado
    FROM detalhe AS d
    FULL OUTER JOIN agregado AS a
        ON a.ano = d.ano
       AND a.phase_key = d.phase_key
    WHERE d.n_ensaios IS DISTINCT FROM a.n_ensaios
)
SELECT
    (SELECT SUM(n_ensaios) FROM detalhe) AS total_detalhe,
    (SELECT SUM(n_ensaios) FROM agregado) AS total_agregado,
    (SELECT COUNT(*) FROM diferencas) AS grupos_diferentes,
    (SELECT COUNT(*) FROM diferencas) = 0 AS resultados_iguais;

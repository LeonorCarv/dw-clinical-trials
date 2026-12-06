-- Consulta 12: Drill-across — novos ensaios e resultados reportados em Portugal
-- Pergunta: Como evoluiram mensalmente os inicios de ensaios e as primeiras disponibilizacoes de resultados no ClinicalTrials.gov?
-- Utilidade: acompanhar, em paralelo, a entrada de estudos e o reporte de resultados de estudos com presenca em Portugal
-- Tecnica OLAP: DRILL-ACROSS entre duas tabelas de factos com granularidades diferentes, atraves de dimensoes conformadas (tempo e pais).
--
-- Fontes:
--   fact_monthly_activity: ensaios iniciados no mes, por pais
--   fact_trial: um ensaio por linha, com a data da primeira publicacao de resultados; o pais e obtido pela bridge_country_group

--   * Agregar CADA facto SEPARADAMENTE antes de juntar os resultados. Nunca fazer JOIN direto entre as duas tabelas de factos.
--   * 'resultados_reportados' conta ensaios cuja PRIMEIRA data de resultados publicados cai nesse mes; nao conta publicacoes cientificas nem o
--     numero de entradas na tabela de resultados
--   * Sao dois fluxos diferentes: os estudos que iniciaram num mes NAO sao necessariamente os que publicaram resultados nesse mesmo mes
--   * Os dados abrangem apenas o conjunto de ensaios selecionados pelo projeto (data de inicio entre 2012 e 2024), nao todos os estudos do pais
--   * Pais significa presenca de centros de investigacao, nao o pais que submeteu/publicou os resultados. Em Portugal, cada ensaio conta uma vez

-- 1) Analise principal: combinar series mensais previamente agregadas.
WITH meses AS (
    SELECT month_key, year_month
    FROM dw.dim_month
    WHERE year_month BETWEEN '2022-01' AND '2024-12'
),
inicios_por_mes AS (
    SELECT
        f.month_key,
        SUM(f.trials_started)::bigint AS ensaios_iniciados
    FROM dw.fact_monthly_activity AS f
    JOIN dw.dim_country AS c
      ON c.country_key = f.country_key
    WHERE c.country_name = 'Portugal'
      AND f.month_key BETWEEN 20220131 AND 20241231
    GROUP BY f.month_key
),
resultados_por_mes AS (
    SELECT
        d.year_month,
        COUNT(*)::bigint AS ensaios_com_primeiros_resultados
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
    JOIN dw.dim_country AS c
      ON c.country_key = b.country_key
    JOIN dw.dim_date AS d
      ON d.date_key = f.results_posted_date_key
    WHERE c.country_name = 'Portugal'
      AND f.has_results = 1
      AND d.full_date >= DATE '2022-01-01'
      AND d.full_date <  DATE '2025-01-01'
    GROUP BY d.year_month
)
SELECT
    m.year_month AS mes,
    COALESCE(i.ensaios_iniciados, 0) AS ensaios_iniciados,
    COALESCE(r.ensaios_com_primeiros_resultados, 0) AS ensaios_com_primeiros_resultados
FROM meses AS m
LEFT JOIN inicios_por_mes AS i
  ON i.month_key = m.month_key
LEFT JOIN resultados_por_mes AS r
  ON r.year_month = m.year_month
ORDER BY m.month_key;

-- 2) Verificacao independente na camada CLEAN para o mesmo periodo e pais.
-- Esperado: iniciados_ok = t; resultados_ok = t.
-- O total de inicios devera ser 281, como na consulta 06.
WITH totais_dw AS (
    SELECT
        (SELECT COALESCE(SUM(f.trials_started), 0)::bigint
         FROM dw.fact_monthly_activity AS f
         JOIN dw.dim_country AS c USING (country_key)
         WHERE c.country_name = 'Portugal'
           AND f.month_key BETWEEN 20220131 AND 20241231
        ) AS iniciados_dw,
        (SELECT COUNT(*)::bigint
         FROM dw.fact_trial AS f
         JOIN dw.bridge_country_group AS b
           ON b.country_group_key = f.country_group_key
         JOIN dw.dim_country AS c
           ON c.country_key = b.country_key
         JOIN dw.dim_date AS d
           ON d.date_key = f.results_posted_date_key
         WHERE c.country_name = 'Portugal'
           AND f.has_results = 1
           AND d.full_date >= DATE '2022-01-01'
           AND d.full_date <  DATE '2025-01-01'
        ) AS resultados_dw
),
totais_clean AS (
    SELECT
        (SELECT COUNT(*)::bigint
         FROM clean.trial_activity_period AS p
         JOIN clean.trial_country AS tc USING (nct_id)
         WHERE tc.country = 'Portugal'
           AND p.start_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS iniciados_clean,
        (SELECT COUNT(*)::bigint
         FROM clean.trial AS t
         JOIN clean.trial_country AS tc USING (nct_id)
         WHERE tc.country = 'Portugal'
           AND t.has_results IS TRUE
           AND t.results_first_posted_date >= DATE '2022-01-01'
           AND t.results_first_posted_date <  DATE '2025-01-01'
        ) AS resultados_clean
)
SELECT
    d.iniciados_dw,
    c.iniciados_clean,
    d.iniciados_dw = c.iniciados_clean AS iniciados_ok,
    d.resultados_dw,
    c.resultados_clean,
    d.resultados_dw = c.resultados_clean AS resultados_ok
FROM totais_dw AS d
CROSS JOIN totais_clean AS c;

-- Consulta 05: Como evoluiu a atividade mensal de ensaios clinicos em Portugal?
-- Utilidade: acompanhar a intensidade da investigacao clinica ao longo do tempo
-- Fonte: DW, snapshot mensal (fact_monthly_activity)
-- Tecnicas: GROUP BY, janela AVG() OVER (media movel), LAG() OVER e calculo da variacao percentual mensal

--   active_trials e SEMIADITIVA: somar as linhas de um MES e de UM PAIS e correto (p.ex., diferentes fases e estados), mas NAO somar meses para obter o numero de ensaios distintos
--   A atividade mensal foi RECONSTRUIDA a partir de datas e estado atual dos estudos, nao observada mensalmente na base AACT

WITH atividade_mensal AS (
    SELECT
        m.month_key,
        m.year_month,
        SUM(f.active_trials)::bigint AS ensaios_ativos
    FROM dw.fact_monthly_activity AS f
    JOIN dw.dim_month AS m
      ON m.month_key = f.month_key
    JOIN dw.dim_country AS c
      ON c.country_key = f.country_key
    WHERE c.country_name = 'Portugal'
      AND m.year_month BETWEEN '2023-01' AND '2026-10'
    GROUP BY m.month_key, m.year_month
),
evolucao AS (
    SELECT
        month_key,
        year_month,
        ensaios_ativos,
        LAG(ensaios_ativos) OVER (ORDER BY month_key) AS ensaios_mes_anterior,
        AVG(ensaios_ativos) OVER (
            ORDER BY month_key
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS media_movel,
        COUNT(*) OVER (
            ORDER BY month_key
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS meses_na_media
    FROM atividade_mensal
)
SELECT
    year_month AS mes,
    ensaios_ativos,
    ensaios_ativos - ensaios_mes_anterior AS diferenca_mes_anterior,
    ROUND(
        100.0 * (ensaios_ativos - ensaios_mes_anterior)
        / NULLIF(ensaios_mes_anterior, 0), 1
    ) AS variacao_percentual,
    CASE WHEN meses_na_media = 3
         THEN ROUND(media_movel, 1)
    END AS media_movel_3_meses
FROM evolucao
ORDER BY month_key;

-- Verificacao independente e pontual: comparar a atividade em outubro/2026 para Portugal entre a tabela de factos e a lista dos ensaios x pais na camada clean. As duas contagens devem coincidir.
SELECT
    (SELECT SUM(f.active_trials)
     FROM dw.fact_monthly_activity f
     JOIN dw.dim_country c USING (country_key)
     WHERE c.country_name = 'Portugal'
       AND f.month_key = 20261031) AS snapshot_outubro_2026,
    (SELECT COUNT(*)
     FROM clean.trial_activity_period p
     JOIN clean.trial_country tc USING (nct_id)
     WHERE tc.country = 'Portugal'
       AND p.start_month <= DATE '2026-10-01'
       AND p.end_month >= DATE '2026-10-01') AS clean_outubro_2026;

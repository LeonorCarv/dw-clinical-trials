-- Consulta 06: Quantos ensaios começaram e terminaram em cada mes em Portugal?
-- Utilidade: comparar o fluxo de novos ensaios com as conclusoes confirmadas
-- Fonte: DW (fact_monthly_activity, dim_month, dim_country)
-- Tecnicas: GROUP BY, medidas aditivas, SUM() OVER (acumulados)

--   O projeto so inclui ensaios com inicio entre 2012 e 2024. Por isso, focamos 2022-2024

--   trials_completed conta apenas conclusoes confirmadas (estado COMPLETED e data final ACTUAL); nao inclui terminacoes antecipadas nem conclusoes sem data final real. 
--   As medidas de fluxo sao aditivas ao longo do tempo

WITH fluxos_mensais AS (
    SELECT
        m.month_key,
        m.year_month,
        COALESCE(SUM(f.trials_started), 0)::bigint AS ensaios_iniciados,
        COALESCE(SUM(f.trials_completed), 0)::bigint AS ensaios_concluidos
    FROM dw.dim_month AS m
    JOIN dw.dim_country AS c
      ON c.country_name = 'Portugal'
    LEFT JOIN dw.fact_monthly_activity AS f
      ON f.month_key = m.month_key
     AND f.country_key = c.country_key
    WHERE m.year_month BETWEEN '2022-01' AND '2024-12'
    GROUP BY m.month_key, m.year_month
)
SELECT
    year_month AS mes,
    ensaios_iniciados,
    ensaios_concluidos,
    ensaios_iniciados - ensaios_concluidos AS saldo_mensal,
    SUM(ensaios_iniciados) OVER (
        ORDER BY month_key
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS iniciados_acumulados,
    SUM(ensaios_concluidos) OVER (
        ORDER BY month_key
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS concluidos_acumulados
FROM fluxos_mensais
ORDER BY month_key;


-- Verificacao independente: totais do periodo Portugal (2022-2024) contra as datas e estados dos ensaios na camada clean
WITH periodo AS (
    SELECT
        MIN(m.month_key) AS primeiro_mes_key,
        MAX(m.month_key) AS ultimo_mes_key
    FROM dw.dim_month m
    WHERE m.year_month BETWEEN '2022-01' AND '2024-12'
),
resumo_snapshot AS (
    SELECT
        COALESCE(SUM(f.trials_started), 0) AS iniciados_dw,
        COALESCE(SUM(f.trials_completed), 0) AS concluidos_dw
    FROM dw.fact_monthly_activity f
    JOIN dw.dim_country c ON c.country_key = f.country_key
    CROSS JOIN periodo p
    WHERE c.country_name = 'Portugal'
      AND f.month_key BETWEEN p.primeiro_mes_key AND p.ultimo_mes_key
),
resumo_clean AS (
    SELECT
        COUNT(DISTINCT p.nct_id) FILTER (
            WHERE p.start_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS iniciados_clean,
        COUNT(DISTINCT p.nct_id) FILTER (
            WHERE p.is_completed
              AND p.end_month BETWEEN DATE '2022-01-01' AND DATE '2024-12-01'
        ) AS concluidos_clean
    FROM clean.trial_activity_period p
    JOIN clean.trial_country tc USING (nct_id)
    WHERE tc.country = 'Portugal'
)
SELECT
    s.iniciados_dw,
    c.iniciados_clean,
    s.concluidos_dw,
    c.concluidos_clean,
    s.iniciados_dw = c.iniciados_clean AS iniciados_ok,
    s.concluidos_dw = c.concluidos_clean AS concluidos_ok
FROM resumo_snapshot s
CROSS JOIN resumo_clean c;

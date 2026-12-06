-- Consulta 08: Em que paises estao presentes mais ensaios clinicos?
-- Utilidade: identificar os paises com mais ensaios no ambito do projeto e distinguir a presenca de um ensaio num pais da sua quota ponderada
-- Fonte: DW (fact_trial, bridge_country_group e dim_country)
-- Tecnicas: GROUP BY, JOIN a tabela ponte, ponderacao e percentagens

-- Um ensaio pode decorrer em varios paises. "Ensaios com presenca" conta o mesmo ensaio uma vez em cada pais onde ocorre; nao se deve somar essa coluna entre paises para obter ensaios distintos no mundo.
-- A quota ponderada distribui um ensaio pelos seus paises segundo a percentagem de centros em cada um (bridge_country_group.weight)

WITH distribuicao AS (
    SELECT
        c.country_name AS pais,
        c.region AS regiao,
        COUNT(*)::bigint AS ensaios_com_presenca,
        SUM(f.trial_count * b.weight) AS quota_ponderada
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
    JOIN dw.dim_country AS c
      ON c.country_key = b.country_key
    GROUP BY c.country_key, c.country_name, c.region
)
SELECT
    pais,
    regiao,
    ensaios_com_presenca,
    ROUND(quota_ponderada, 1) AS ensaios_ponderados,
    ROUND(
        100.0 * quota_ponderada /
        NULLIF((SELECT SUM(trial_count) FROM dw.fact_trial), 0),
        1
    ) AS percentagem_ponderada_do_total
FROM distribuicao
WHERE pais <> 'Unknown' -- Sem pais identificado: excluir do ranking, nao do total
ORDER BY ensaios_com_presenca DESC, pais
LIMIT 15;


-- Verificacao independente do ranking (inclui tambem 'Unknown'):
-- 1) A soma ponderada de todos os paises deve ser 118940 ensaios
-- 2) O numero de pares ensaio-pais deve coincidir com a camada clean
WITH totais AS (
    SELECT
        SUM(f.trial_count * b.weight) AS total_ponderado,
        COUNT(*)::bigint AS pares_ensaio_pais
    FROM dw.fact_trial AS f
    JOIN dw.bridge_country_group AS b
      ON b.country_group_key = f.country_group_key
),
referencia AS (
    SELECT SUM(trial_count)::bigint AS total_dw FROM dw.fact_trial
)
SELECT
    ROUND(t.total_ponderado, 0) AS total_ponderado,
    r.total_dw,
    ROUND(t.total_ponderado, 0) = r.total_dw AS ponderacao_ok,
    t.pares_ensaio_pais,
    (SELECT COUNT(*) FROM clean.trial_country) AS pares_clean,
    t.pares_ensaio_pais = (SELECT COUNT(*) FROM clean.trial_country) AS pares_ok
FROM totais AS t
CROSS JOIN referencia AS r;

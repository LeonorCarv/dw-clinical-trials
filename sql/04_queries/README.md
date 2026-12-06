# Consultas SQL — Clinical Trials Data Warehouse

Este diretório contém as consultas de exploração, análise multidimensional e validação do **Data Warehouse de Ensaios Clínicos**. As análises procuram responder a perguntas relevantes para entidades que acompanham a investigação clínica, demonstrando ao mesmo tempo técnicas de SQL analítico e conceitos de modelação dimensional estudados nas aulas.

## 1. Dados e âmbito

- **Origem:** extrato da base AACT / ClinicalTrials.gov, com referência a **22 de novembro de 2026**.
- **População analisada:** **118 940 ensaios distintos**, selecionados com datas de início entre **2012 e 2024** e classificados nas áreas de oncologia, neurologia, cardiovascular e doenças infecciosas.
- **Base de dados local:** PostgreSQL, base `aact`.
- **Esquemas:** `staging` (extrato carregado), `clean` (dados tratados) e `dw` (modelo dimensional).
- **Factos do DW:** `dw.fact_trial` (118 940 linhas), `dw.fact_monthly_activity` (1 388 118 linhas) e `dw.agg_trials_year` (3 405 linhas).
- **Notas de cobertura:** um ensaio pode pertencer a várias áreas terapêuticas e decorrer em vários países. A seleção efetuada **não representa todos os ensaios do mundo** nem todos os ensaios existentes em Portugal.

A construção inicial do DW foi executada e concluiu as verificações de qualidade previstas no pipeline (**23 testes de limpeza, 24 de dimensões e 33 de factos; todos com `ok = t`**). As verificações locais de cada consulta constam do respetivo ficheiro SQL.

## 2. Índice das consultas

| Ficheiro | Pergunta / finalidade | Fontes principais | Técnicas demonstradas |
|---|---|---|---|
| [`01_scope_by_area.sql`](./01_scope_by_area.sql) | Quantos ensaios existem em cada área terapêutica? | `staging.scope_trial_area` | `JOIN`, `GROUP BY`, `COUNT(DISTINCT)`; sobreposição de categorias |
| [`02_scope_volumes.sql`](./02_scope_volumes.sql) | Que volume de dados foi extraído e carregado? | Tabelas `staging` | `COUNT`, `SUM`, `UNION ALL`; caracterização de fontes |
| [`03_trials_by_year_phase.sql`](./03_trials_by_year_phase.sql) | Como evoluíram os inícios por ano e fase clínica? | `dw.agg_trials_year`, dimensões de ano e fase | `ROLLUP`, `GROUPING`, `SUM` |
| [`04_phase_sponsor_analysis.sql`](./04_phase_sponsor_analysis.sql) | Como se distribuem os ensaios por fase e setor do patrocinador principal? | `dw.agg_trials_year`, dimensões de fase e patrocinador | `CUBE`, `GROUPING` |
| [`05_monthly_activity.sql`](./05_monthly_activity.sql) | Como evoluiu a atividade mensal em Portugal? | `dw.fact_monthly_activity`, mês e país | Medida semiaditiva, `LAG`, `AVG() OVER`, média móvel |
| [`06_starts_completions.sql`](./06_starts_completions.sql) | Quantos ensaios começaram e terminaram em cada mês em Portugal? | `dw.fact_monthly_activity`, mês e país | Medidas de fluxo aditivas, `SUM() OVER`, acumulados |
| [`07_top_sponsors.sql`](./07_top_sponsors.sql) | Quais são os cinco principais grupos de patrocinadores em cada setor? | `dw.fact_trial`, `dw.dim_sponsor` | `ROW_NUMBER`, `RANK`, `PARTITION BY` |
| [`08_geographic_distribution.sql`](./08_geographic_distribution.sql) | Em que países estão presentes mais ensaios? | `dw.fact_trial`, ponte de países, `dw.dim_country` | *Bridge table*, relação muitos-para-muitos, ponderação |
| [`09_results_reporting.sql`](./09_results_reporting.sql) | Que proporção dos ensaios concluídos tem resultados reportados? | `dw.agg_trials_year`, fase e setor | `GROUPING SETS`, `GROUPING`, rácios de somas |
| [`10_trial_duration.sql`](./10_trial_duration.sql) | Como varia a duração média por fase e setor? | `dw.agg_trials_year`, fase e setor | `GROUPING SETS`, média obtida de soma e contagem |
| [`11_performance_comparison.sql`](./11_performance_comparison.sql) | A tabela anual agregada acelera a mesma análise? | `dw.fact_trial`, `dw.agg_trials_year` | `EXPLAIN (ANALYZE, BUFFERS)`, comparação de planos |
| [`12_drill_across.sql`](./12_drill_across.sql) | Como evoluem os inícios e os primeiros reportes de resultados em Portugal? | `dw.fact_monthly_activity`, `dw.fact_trial` | *Drill-across*, agregação separada e junção ao nível do mês |

Os ficheiros **01–02** são exploratórios; **03–10** constituem as oito análises de negócio principais; **11** é uma avaliação técnica de desempenho; **12** complementa a análise multidimensional, cruzando medidas de diferentes factos.

## 3. Resultados obtidos nas execuções locais

Os resultados abaixo foram obtidos pela execução dos scripts no PostgreSQL local com o extrato indicado acima. São **resultados observados**, não valores simulados. A última consulta de cada ficheiro, quando aplicável, é uma verificação e não uma segunda pergunta de negócio.

### 01 — Âmbito por área terapêutica

- Oncologia: **48 973** ensaios; neurologia: **36 809**; cardiovascular: **26 957**; doenças infecciosas: **20 241**.
- **118 940** ensaios distintos estão associados a pelo menos uma área (`cobertura_ok = t`).
- Existem **132 980 pares ensaio–área**; **13 673 ensaios** pertencem a mais do que uma área.
- **Interpretação:** não se devem somar as contagens por área e designar a soma como número de ensaios distintos.

### 02 — Volumes do extrato

- **118 940** ensaios; **205 285** registos de patrocinadores; **241 497** intervenções; **1 303 182** registos de condições; **913 860** registos de eventos adversos.
- **182 181** linhas ensaio–país em `staging.site_counts`, correspondentes a **973 705 centros** pela soma de `n_sites`.
- **21 593** ensaios têm resultados assinalados no extrato; existem **48 266** registos em `result_groups`.
- **Interpretação:** contar linhas da tabela de centros não equivale a contar os próprios centros; uma linha pode conter `n_sites > 1`.

### 03 — Inícios de ensaios por ano e fase (2012–2024)

- Inícios por ano: **6 266 em 2012**, **11 832 em 2021** (máximo do período) e **11 622 em 2024**.
- O valor de 2024 é cerca de **85,5% superior** ao de 2012, **no âmbito da amostra selecionada**.
- `ROLLUP` apresenta as linhas de ano e fase, os totais anuais e o total geral: **118 940** ensaios.
- As categorias `Not applicable` e `Unknown` são preservadas, para não excluir ensaios dos totais.

### 04 — Fases e setores dos patrocinadores

- Setor **Academic and non-profit**: **87 227** ensaios (73,3%); **Industry**: **26 202** (22,0%); **Government**: **5 480** (4,6%); **Unknown**: **31**.
- Na **Phase 1**, a indústria tem **6 422** ensaios e o setor académico/não lucrativo **5 237**. Na **Phase 2**, os valores são **5 488** e **14 146**, respetivamente.
- `CUBE` produz resultados por fase e setor, totais por fase, totais por setor e total geral (**118 940**).
- O setor é o do **patrocinador principal**, não o de todos os patrocinadores associados ao ensaio.

### 05 — Atividade mensal em Portugal (2023-01 a 2026-10)

- **419** ensaios ativos em janeiro de 2023; máximo observado de **429** em junho de 2024; **306** em outubro de 2026.
- A contagem da coorte analisada diminuiu cerca de **27,0%** entre o primeiro e o último mês apresentados.
- `LAG` calcula a variação face ao mês anterior; `AVG() OVER` calcula a média móvel de três meses.
- **Verificação:** outubro de 2026 em Portugal = **306** no snapshot e **306** na camada `clean`.
- **Limitação decisiva:** a coorte não contém ensaios iniciados depois de 2024; a descida posterior **não prova** uma diminuição da atividade clínica total em Portugal. Os estados mensais foram reconstruídos a partir dos dados disponíveis no snapshot, não observados mês a mês na origem.

### 06 — Inícios e conclusões mensais em Portugal (2022–2024)

| Ano | Ensaios iniciados | Conclusões confirmadas |
|---|---:|---:|
| 2022 | 101 | 56 |
| 2023 | 87 | 67 |
| 2024 | 93 | 55 |
| **Total** | **281** | **178** |

- A diferença de fluxos no intervalo é **+103**; **não** significa que 103 dos ensaios iniciados no período ainda estejam ativos: os ensaios concluídos podem ter começado antes de 2022.
- A medida `trials_completed` exige conclusão confirmada segundo as regras do snapshot (estado `COMPLETED` e data final `ACTUAL`); não inclui terminações antecipadas como conclusões normais.
- `SUM() OVER` calcula os acumulados desde janeiro de 2022, e não desde o início histórico do dataset.
- **Verificações:** inícios **281 = 281** e conclusões **178 = 178** (`iniciados_ok = t`, `concluidos_ok = t`).

### 07 — Ranking dos grupos de patrocinadores

| Setor | Grupo com mais ensaios | Ensaios | Peso no respetivo setor |
|---|---|---:|---:|
| Academic and non-profit | M.D. Anderson Cancer Center | 1 132 | 1,3% |
| Government | National Cancer Institute (NCI) | 905 | 16,5% |
| Industry | GSK | 731 | 2,8% |

- O ranking é calculado **separadamente por setor**, através de `PARTITION BY`.
- `ROW_NUMBER` atribui uma posição única; `RANK` permite empates (visíveis, por exemplo, no setor `Unknown`).
- A soma de todos os ensaios por grupo de patrocinador coincide com `fact_trial`: **118 940** (`ok = t`).
- A análise refere-se ao **lead sponsor** e usa `sponsor_group` para consolidar nomes quando a classificação existe.

### 08 — Distribuição geográfica

- Países com mais ensaios com presença: **Estados Unidos (42 821)**, **China (14 870)**, **França (9 661)**, **Canadá (7 786)** e **Espanha (7 111)**.
- Na contagem ponderada, os Estados Unidos correspondem a **38 630,2 ensaios equivalentes** (**32,5%** do total ponderado).
- **Verificações:** **189 939** pares ensaio–país em `dw` e em `clean`; soma dos pesos dos ensaios = **118 940** (`ponderacao_ok = t`, `pares_ok = t`).
- `ensaios_com_presenca` conta um estudo em cada país onde ocorre; a quota ponderada distribui a unidade do ensaio conforme os pesos de centros da tabela ponte. Os valores ponderados são **unidades equivalentes**, não contagens de ensaios distintos.

### 09 — Resultados reportados em ensaios concluídos (inícios 2012–2021)

- **48 828** ensaios classificados como concluídos; **14 715** com resultados reportados no ClinicalTrials.gov; taxa global **30,1%**.
- Taxas por setor: **Industry 49,9%**, **Government 39,2%**, **Academic and non-profit 22,4%**.
- Exemplo na Phase 3: **75,8%** na indústria e **23,2%** no setor académico/não lucrativo.
- `GROUPING SETS` obtém detalhe por fase/setor, subtotais e total geral; cada percentagem é calculada como **soma de ensaios concluídos com resultados / soma de ensaios concluídos**, sem fazer médias simples das percentagens dos grupos.
- **Verificações:** **48 828 = 48 828** e **14 715 = 14 715** (`concluidos_ok = t`, `resultados_ok = t`).
- **Limitação:** reporte no ClinicalTrials.gov não equivale a publicação em revista científica nem permite, por si só, concluir incumprimento de obrigações de divulgação.

### 10 — Duração média (inícios 2012–2021)

- **85 081** ensaios no período; **57 369** com duração calculável (**67,4%**).
- Soma das durações conhecidas: **1 978 487,8 meses**; média global: **34,5 meses**.
- Média por setor: **Government 38,0 meses**, **Academic and non-profit 35,3**, **Industry 31,9**.
- A duração é aproximada (dias / 30,4375), calculada quando as datas de início e fim são reais. **Não corresponde necessariamente apenas a ensaios com estado `COMPLETED`**.
- A média global resulta de `SUM(sum_duration_months) / SUM(n_with_duration)`, e **não** da média simples das médias por grupo.
- **Verificações:** contagem de durações **57 369 = 57 369**; soma das durações **1 978 487,8 = 1 978 487,8** (`contagem_ok = t`, `soma_ok = t`). A análise não deve generalizar automaticamente a duração média aos ensaios sem datas reais.

### 11 — Comparação de desempenho: detalhe versus agregado

A mesma análise de ensaios iniciados por ano e fase (2012–2024) foi executada sobre dois factos com diferentes granularidades, com `EXPLAIN (ANALYZE, BUFFERS)`.

| Indicador | `dw.fact_trial` | `dw.agg_trials_year` |
|---|---:|---:|
| Linhas da tabela percorridas no plano observado | 118 940 | 3 405 |
| Tempo de execução da medição registada | **70,594 ms** | **2,465 ms** |
| Blocos partilhados com `hit` no operador de topo | 1 994 | 198 |

- Na medição registada, a versão agregada foi aproximadamente **28,6 vezes mais rápida**.
- Ambas produziram os mesmos **114 grupos**, totalizando **118 940 ensaios**, sem diferenças (`grupos_diferentes = 0`, `resultados_iguais = t`).
- **Nota metodológica:** esta é **uma medição inicial**, não um *benchmark* estatístico. Os tempos dependem de cache, hardware, carga e plano de execução. Repetir várias vezes, anotar os dois `Execution Time` e comparar a **mediana** de cada alternativa antes de apresentar uma melhoria típica no relatório. Não alterar os dados entre medições.

### 12 — Drill-across: ensaios iniciados e primeiros resultados em Portugal (2022–2024)

| Ano | Ensaios iniciados | Ensaios com primeiro reporte de resultados no ano |
|---|---:|---:|
| 2022 | 101 | 38 |
| 2023 | 87 | 43 |
| 2024 | 93 | 53 |
| **Total** | **281** | **134** |

- Os inícios vêm de `dw.fact_monthly_activity`. Os primeiros reportes vêm de `dw.fact_trial`, recorrendo à dimensão de datas e à tabela ponte de países.
- **Drill-across:** cada facto é agregado **separadamente ao mesmo nível de mês**; só depois se juntam as séries. Não se faz `JOIN` direto entre factos com granularidades diferentes.
- **Verificações:** inícios **281 = 281** e primeiros resultados **134 = 134** (`iniciados_ok = t`, `resultados_ok = t`).
- O país representa **presença de centros no ensaio**, não o local de publicação dos resultados. Os ensaios que começaram num mês não têm de ser os que reportaram resultados nesse mês. **134 / 281 não é uma taxa de reporte.**

## 4. Como executar

Depois de instalar e carregar o DW conforme o `README.md` principal do repositório, executar os scripts a partir da **raiz do projeto**. Exemplo em Windows PowerShell, usando o `psql` instalado:

```powershell
& "C:\Program Files\PostgreSQL\19\bin\psql.exe" -h localhost -U postgres -d aact -v ON_ERROR_STOP=1 -P pager=off -f ".\sql\04_queries\03_trials_by_year_phase.sql"
```

Substituir o nome do ficheiro para executar as restantes consultas (`01` a `12`). A flag `ON_ERROR_STOP=1` faz a execução parar se existir um erro SQL. Cada ficheiro contém comentários e, quando aplicável, um `SELECT` adicional de verificação. Os valores dos testes referem-se ao extrato utilizado neste projeto.

### Repetição da comparação de desempenho

Executar `11_performance_comparison.sql` várias vezes na mesma instalação e condições, guardando os valores de `Execution Time` correspondentes a **A (detalhe)** e **B (agregado)**. Registar uma tabela de medições e calcular a mediana de cada série; não escolher apenas a execução mais favorável. A validação de igualdade de resultados no final do ficheiro deve continuar a apresentar `resultados_iguais = t`.

## 5. Regras de interpretação e boas práticas

1. **Âmbito e referência temporal.** Todos os valores são relativos à seleção de quatro áreas e ensaios iniciados entre 2012 e 2024. Os resultados de 2025–2026 são de acompanhamento desta coorte; não incluem ensaios iniciados nesses anos.
2. **Snapshots reconstruídos.** A atividade mensal foi inferida a partir das datas, dos estados e das regras de limpeza do extrato de novembro de 2026. Não equivale à recolha sucessiva de snapshots operacionais históricos.
3. **Aditividade.** Inícios e conclusões mensais são medidas de fluxo que podem ser somadas no tempo. Ensaios ativos são uma medida **semiaditiva**: não somar meses para obter ensaios únicos. Também não somar presenças de países para obter um total mundial de ensaios distintos.
4. **Relações muitos-para-muitos.** Áreas e países podem repetir um ensaio. As tabelas ponte e as ponderações devem ser aplicadas conforme a pergunta analítica.
5. **Totais OLAP.** Linhas de detalhe, subtotais e total geral obtidas por `ROLLUP`, `CUBE` e `GROUPING SETS` são níveis alternativos de apresentação — **não devem ser somadas umas às outras**.
6. **Taxas e médias.** Calcular taxas por numerador/denominador e médias por soma/contagem das observações válidas; não fazer médias simples de percentagens ou médias de grupos com tamanhos diferentes.
7. **Resultados e durações.** O indicador de reporte refere-se a resultados disponibilizados no ClinicalTrials.gov. As durações dependem de datas reais conhecidas; a ausência de datas e as diferenças entre grupos condicionam a comparação.
8. **Interpretação descritiva.** As diferenças por fase, patrocinador, país ou ano não provam causalidade, eficácia clínica ou incumprimento legal.

## 6. Utilização no relatório e na visualização

Para documentar cada consulta no relatório, utilizar o seguinte esquema: **pergunta de negócio → utilidade → factos e dimensões → técnica analítica → resultados essenciais → validação → limitações**. Não é necessário reproduzir as tabelas completas de 45 ou 128 linhas: bastam alguns resultados relevantes e uma explicação dos subtotais.

As consultas constituem a base da análise. Os futuros dashboards podem apresentar tendências, comparações por fase e patrocinador, atividade mensal e distribuição geográfica, mas devem manter visíveis as definições dos indicadores e os filtros de período e população aplicados. A execução das consultas e das verificações aqui descritas **não substitui** a validação posterior das medidas implementadas no Power BI.

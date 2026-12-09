# Dashboard

Interactive Power BI dashboard of the clinical trials data warehouse
(`visualization_ct.pbix`). It presents the main analyses of
`sql/04_queries/` for readers who do not write SQL. See Section 6 of the
report for a description of each page.

## Opening the dashboard

1. Install Power BI Desktop (Windows).
2. Build the warehouse as described in the main `README.md`.
3. Open `visualization_ct.pbix`. The data are imported, so the pages can be
   read without a database connection.
4. To refresh the data from your own build, go to
   **Transform data > Data source settings**, point the PostgreSQL source to
   your server (`localhost`, database `aact`), enter your credentials and
   select **Refresh**.

## Pages

| Page | Content | Filters | Queries |
|---|---|---|---|
| Clinical Trials Overview | Trials by start year, phase, sector and area; leading sponsors | Start year, phase | 01, 03, 04, 07 |
| Monthly Activity by Country | Active trials, starts, completions and first results by month | Country, activity year | 05, 06, 12 |
| Geographic Distribution | Trials with sites and weighted trials in eight countries | None | 08 |
| Results Reporting & Duration | Reporting rate and mean duration by sector | Phase, sector | 09, 10 |
| Participant Recruitment | Participants with and without the very large trials | None | 13 |
| Before & After the US Final Rule | Results reporting before and after the rule | None | 14 |
| Data & SQL Notes | Scope, definitions and reference values | None | 01 to 14 |

## Tables of the data model

Most visuals on trends, phases, results, duration and participants read the
aggregate table `dw.agg_trials_year` with the conformed dimensions start year
(`dw.dim_year`), phase and sponsor type. The pages that need more detail use
tables built with SQL queries on schema `dw`. These queries are stored in the
`.pbix` file and can be read in Power BI Desktop under
**Transform data > Advanced Editor**.

| Table in Power BI | Source | Pages |
|---|---|---|
| `dw agg_trials_year` | `dw.agg_trials_year` | Overview, Results Reporting & Duration, Participant Recruitment |
| `dw dim_year` | `dw.dim_year` | Overview, Participant Recruitment |
| `Phase` | SQL query in the `.pbix` | Overview, Results Reporting & Duration |
| `Sponsor Type` | SQL query in the `.pbix` | Overview, Results Reporting & Duration |
| `Therapeutic Areas` | SQL query in the `.pbix` | Overview |
| `Sponsor Ranking` | SQL query in the `.pbix` | Overview |
| `Monthly Activity` | SQL query in the `.pbix` | Monthly Activity by Country |
| `Countries` | SQL query in the `.pbix` | Monthly Activity by Country |
| `Months` | SQL query in the `.pbix` | Monthly Activity by Country |
| `Country Distribution` | SQL query in the `.pbix` | Geographic Distribution |
| `Recruitment by Phase` | SQL query in the `.pbix` | Participant Recruitment |
| `Final Rule` | SQL query in the `.pbix` | Before & After the US Final Rule |
## Limitations

The areas, the leading sponsors, the countries and the Final Rule comparison
cannot be filtered by year or phase, only eight countries are shown in the
geographic page, and the regions and income groups of `dim_country` are not
used. No page lists individual trials.
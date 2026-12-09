# Clinical Trials Data Warehouse

Lab assignment for the Data Warehouses course (MECD, FEUP, 2026/2027).

|                  Name                   | Student number |
|------------------------------------------|----------------|
| Lara Ribeiro       | 202306672 |
| Maria Benedita Marques                  | 202306688 |
| Maria Leonor Carvalho | 202307522 |
| Mariana Pinho | 202306234 |

## Data source
AACT (Aggregate Analysis of ClinicalTrials.gov), https://aact.ctti-clinicaltrials.org
Snapshot used: PostgreSQL dump from 2026-11-22.

## Scope
- Interventional trials only
- Start date between 2012-01-01 and 2024-12-31
- Four therapeutic areas, based on MeSH ancestor terms:
  oncology, neurology, cardiovascular and infectious diseases
- 118,940 trials (13,673 belong to more than one area)

## Getting the data

### Option A: load the project extract (recommended)
The subset used in the project is versioned in `data/extract/` as compressed CSV files.

1. Install PostgreSQL 14 or later and create an empty database called `aact`.
2. Run `sql/00_setup/01_create_schemas.sql`.
3. Create the staging tables with psql (pgAdmin does not accept some commands in this file):
   ```powershell
   .\psql.exe -U postgres -d aact -f "PATH\TO\REPO\sql\01_staging\03_staging_ddl.sql"
   ```
4. Copy `.env.example` to `.env` and fill in your credentials.
5. Install the dependencies and load the data:
   ```
   pip install -r requirements.txt
   python etl/load_extract.py
   ```
6. Clean the data and check the result (see `sql/01_staging/README.md`):
   ```powershell
   .\psql.exe -U postgres -d aact -f "PATH\TO\REPO\sql\01_staging\04_clean.sql"
   .\psql.exe -U postgres -d aact -f "PATH\TO\REPO\sql\01_staging\05_check_clean.sql"
   ```
7. Build the dimensions (see `sql/02_dimensions/README.md`):
   ```powershell
   .\psql.exe -U postgres -d aact -f "PATH\TO\REPO\sql\02_dimensions\00_run_all.sql"
   ```
8. Build the fact tables (see `sql/03_facts/README.md`):
   ```powershell
   .\psql.exe -U postgres -d aact -f "PATH\TO\REPO\sql\03_facts\00_run_all.sql"
   ```

Steps 6 to 8 can also be run with one command (about 4 minutes), e.g. from a
terminal in VS Code opened in the repository folder:
```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d aact -f sql\run_all.sql
```
Every check printed must show `ok = t` (`t` = true).

### Option B: rebuild the extract from the full AACT dump
Only needed to change the scope or regenerate the extract.

1. Download the AACT dump used in the project (snapshot 2026-11-22) from
   [Google Drive](https://drive.google.com/drive/folders/1pIjUbWSEmWF7qcjCbke5Alnunfh8cWyr?usp=sharing) and restore it (see `sql/00_setup/README.md`).
   The same snapshot is also available in the AACT snapshot history.
2. Run `sql/00_setup/01_create_schemas.sql`.
3. Run `sql/01_staging/01_define_scope.sql` and `sql/01_staging/02_extract_subset.sql`.
4. Export the extract with `python etl/export_extract.py`.

## Pipeline
```
ctgov (AACT source) -> staging (project subset) -> clean (cleaned data) -> dw (dimensional model)
```

| Step | Files |
|---|---|
| Setup | `sql/00_setup/` |
| Scope and extraction | `sql/01_staging/01-03`, `etl/export_extract.py` |
| Cleaning | `sql/01_staging/04_clean.sql`, `05_check_clean.sql` |
| Dimensions | `sql/02_dimensions/` |
| Facts | `sql/03_facts/` |
| Everything after loading (cleaning, dimensions, facts) | `sql/run_all.sql` |
| Analytical queries | `sql/04_queries/` |

## Dimensional model
Three fact tables share the conformed dimensions Date, Therapeutic area,
Phase, Sponsor type and Audit (Country is shared by the first two):

- `fact_trial`: accumulating snapshot, one row per trial;
- `fact_monthly_activity`: periodic snapshot of active trials per month;
- `agg_trials_year`: aggregate of `fact_trial` by start year.

![Dimensional model](docs/dimensional_model.drawio.png)

- Bus matrix: [`docs/bus_matrix.md`](docs/bus_matrix.md)
- Dimensions and facts dictionary: [`docs/data_dictionary.md`](docs/data_dictionary.md)

## Repository structure
- `data/extract/` project subset (compressed CSV), described in `data/README.md`
- `sql/` warehouse creation scripts and analytical queries
- `etl/` export and load scripts
- `docs/` bus matrix, data dictionary and model diagram
- `report/` final report (`report/report.pdf`)
- `dashboard/` Power BI dashboard
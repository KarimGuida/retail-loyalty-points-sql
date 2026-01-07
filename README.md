# Retail Loyalty Points System (SQL)

## Overview
Implemented a points-based loyalty system that allows customers to **earn** and **redeem** points from retail purchases.
The system enforces business rules, keeps a transaction ledger for auditability, and supports analytics-ready reporting.

## What this project demonstrates
- SQL data modeling (staging → core → loyalty tables, keys, constraints)
- Business logic implementation (earn/redeem rules with validation)
- Auditability via a points ledger (positive earns, negative redeems)
- Reporting queries for decision-making and customer insights
- Python data preparation workflow (cleaning → load-ready export)

## Tech stack
- SQL Server (T‑SQL)
- Python (pandas) for data cleaning (`python/01_data_cleaning.ipynb`)

## Repository map
- `sql/` — runnable scripts (schema, procedures, reporting, demo)
- `docs/` — business rules + data dictionary
- `diagrams/` — ERD artifacts (Mermaid/HTML)
- `sql/legacy/` — original consolidated scripts (kept for reference)

## How to run (quick demo with sample data)
1. Run `sql/00_database.sql`
2. Run `sql/01_schema.sql`
3. Run `sql/02_seed_sample_data.sql`
4. Run `sql/03_triggers.sql`, `sql/04_functions.sql`, `sql/05_procedures.sql`
5. Run `sql/08_reporting_queries.sql`
6. Optional demo: `sql/09_demo.sql`

## How to run (full dataset)
The full dataset is intentionally **not committed**.  
To load your local cleaned CSV:
1. Put your file somewhere locally (example: `C:\PATH\TO\online_retail_II_cleaned.csv`)
2. Update the path inside `sql/02_load_data_bulk.sql`
3. Run `sql/02_load_data_bulk.sql`

## Notes on data
This repository excludes large/raw data files by default via `.gitignore`.


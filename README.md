# BigQuery Orders Curation Pipeline

![Google Cloud](https://img.shields.io/badge/Google_Cloud-asia--south1-4285F4?logo=googlecloud&logoColor=white)
![BigQuery](https://img.shields.io/badge/BigQuery-Serverless_SQL-669DF6?logo=googlebigquery&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

Serverless data ingestion and curation pipeline on Google Cloud Platform (`asia-south1`). Raw CSV data lands in Cloud Storage, loads into a schema-on-read `STRING` staging table in BigQuery, and transforms via GoogleSQL and Python into typed, deduplicated, and quarantined curated tables.

## Architecture

```text
data/orders_sample.csv
        │
        ▼  (gcloud storage cp)
gs://industrial-gist-325210-raw-landing/orders/
        │
        ▼  (bq load — all STRING schema)
raw_staging.orders_raw  (6 rows)
        │
        ▼  (scripts/curate_orders.py — GoogleSQL)
   ┌────┴─────────────────────────┐
   ▼                              ▼
curated_data.orders_clean     curated_data.orders_quarantine
   (2 valid rows)                 (3 rejected rows + reason)
   [1 exact duplicate filtered]

```


## Repository Structure


```text
bigquery-orders-curation-pipeline/
├── LICENSE
├── README.md
├── requirements.txt
├── run_pipeline.sh          # End-to-end GCS -> BigQuery curation pipeline
├── data/
│   └── orders_sample.csv
├── docs/
│   ├── day-01.md
│   └── day-02.md
├── scripts/
│   └── curate_orders.py
└── sql/
    └── curate_orders.sql    # BigQuery SQL normalization & clean/quarantine split
```

- `data/orders_sample.csv` — Sample 6-row orders dataset containing valid records, an exact duplicate, a negative amount, a missing order ID, and malformed numeric/date strings.
- `scripts/curate_orders.py` — Repeatable Python runner using `google-cloud-bigquery` to build `curated_data.orders_clean` and `curated_data.orders_quarantine`.
- `docs/day-01.md` — Cloud Storage landing setup and raw BigQuery staging (`raw_staging.orders_raw`).
- `docs/day-02.md` — SQL curation, deduplication, quarantine logic, and Python automation (`curated_data`).
- `requirements.txt` — Python dependencies (`google-cloud-bigquery`).

## Quickstart

```bash
# 1. Upload raw CSV to Cloud Storage landing bucket
gcloud storage cp data/orders_sample.csv gs://industrial-gist-325210-raw-landing/orders/

# 2. Load raw STRING table into BigQuery
bq load --location=asia-south1 --source_format=CSV --skip_leading_rows=1 --replace \
  industrial-gist-325210:raw_staging.orders_raw \
  gs://industrial-gist-325210-raw-landing/orders/orders_sample.csv \
  order_id:STRING,customer_id:STRING,amount:STRING,order_date:STRING,status:STRING

# 3. Run Python curation pipeline
pip install -r requirements.txt
python3 scripts/curate_orders.py
```

## Verification Summary

| **Layer / Table** | **Row Count** | **Notes** |
| :--- | :--- | :--- |
| `raw_staging.orders_raw` | 6 | All source rows preserved verbatim as `STRING` |
| `curated_data.orders_clean` | 2 | Validated `NUMERIC` amounts, `DATE` values, standardized status, deduplicated |
| `curated_data.orders_quarantine` | 3 | Isolated invalid rows with `quarantine_reason` and `quarantined_at` timestamp |

## Documentation Log

* [Day 01 — Cloud Storage Landing & BigQuery Raw Staging](docs/day-01.md)
* [Day 02 — Curated Layer, Quarantine Isolation & Python Runner](docs/day-02.md)

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details (Copyright © 2026 Ananyaja Debadipta).
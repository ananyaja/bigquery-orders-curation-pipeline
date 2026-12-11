# BigQuery Orders Curation Pipeline

![Google Cloud](https://img.shields.io/badge/Google_Cloud-asia--south1-4285F4?logo=googlecloud&logoColor=white)
![BigQuery](https://img.shields.io/badge/BigQuery-Serverless_SQL-669DF6?logo=googlebigquery&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-CLI_Automation-4EAA25?logo=gnubash&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

Serverless data ingestion and curation pipeline on Google Cloud Platform (`asia-south1`). Raw CSV data lands in Cloud Storage, loads into a staging table in BigQuery (`raw_staging`), and transforms via GoogleSQL (`sql/curate_orders.sql`) or Python into typed, validated, and quarantined curated tables (`curated_data`).

## Architecture

```text
gs://industrial-gist-325210-raw-landing/orders/messy_orders.csv
        │
        ▼  (run_pipeline.sh — bq load --autodetect --replace)
raw_staging.orders_raw  (5 rows)
        │
        ▼  (sql/curate_orders.sql — GoogleSQL)
   ┌────┴─────────────────────────┐
   ▼                              ▼
curated_data.orders_clean     curated_data.orders_quarantine
   (3 valid rows)                 (2 rejected rows + reason)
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

- `run_pipeline.sh` — End-to-end Bash runner that verifies the GCS source object, ensures target datasets exist in `asia-south1`, loads `messy_orders.csv` into `raw_staging.orders_raw`, executes `sql/curate_orders.sql`, and reconciles row counts across all layers.
- `sql/curate_orders.sql` — Multi-statement BigQuery GoogleSQL script that trims strings, parses multi-format dates and currency amounts safely, and splits records into `curated_data.orders_clean` and `curated_data.orders_quarantine`.
- `data/orders_sample.csv` — Sample 6-row orders dataset used in the earlier Python runner.
- `scripts/curate_orders.py` — Alternative Python runner using `google-cloud-bigquery`.
- `docs/day-01.md` — Cloud Storage landing setup and raw BigQuery staging (`raw_staging.orders_raw`).
- `docs/day-02.md` — SQL curation, deduplication, quarantine logic, and Python automation (`curated_data`).
- `requirements.txt` — Python dependencies (`google-cloud-bigquery`).

## Quickstart (Bash + GoogleSQL Pipeline)

All CSV files matched by the wildcard URI must share the same column schema (`order_id,customer_name,order_date,amount,status`).

Shell

```shell
chmod +x run_pipeline.sh

# Default: ingest all matching CSVs under gs://industrial-gist-325210-raw-landing/orders/*.csv
./run_pipeline.sh

# Optional: target a specific file or prefix
./run_pipeline.sh "gs://industrial-gist-325210-raw-landing/orders/messy_orders.csv"
```

### Alternative: Python Runner (`orders_sample.csv`)

```shell
gcloud storage cp data/orders_sample.csv gs://industrial-gist-325210-raw-landing/orders/

bq load --location=asia-south1 --source_format=CSV --skip_leading_rows=1 --replace \
  industrial-gist-325210:raw_staging.orders_raw \
  gs://industrial-gist-325210-raw-landing/orders/orders_sample.csv \
  order_id:STRING,customer_id:STRING,amount:STRING,order_date:STRING,status:STRING

pip install -r requirements.txt
python3 scripts/curate_orders.py
```

## Verification Summary (`messy_orders.csv`)

| **Layer / Table** | **Row Count** | **Notes** |
| --- | --- | --- |
| `raw_staging.orders_raw` | 5 | Active raw batch loaded from<br>`messy_orders.csv` |
| `curated_data.orders_clean` | 3 | Trimmed names, standardized `DATE`<br>values, `NUMERIC` amounts, uppercased<br>status |
| `curated_data.orders_quarantine` | 2 | Isolated invalid/null rows with<br>`quarantine_reason` and `quarantined_at`<br>timestamp |

## Documentation Log

- [Day 01 — Cloud Storage Landing & BigQuery Raw Staging](docs/day-01.md)
- [Day 02 — Curated Layer, Quarantine Isolation & Python Runner](docs/day-02.md)

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details (Copyright © 2026 Ananyaja Debadipta).


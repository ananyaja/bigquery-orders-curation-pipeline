# Day 01 — Cloud Storage Landing & BigQuery Raw Staging

## Objective
Establish an immutable raw staging layer in `asia-south1` where incoming CSV files are stored in Cloud Storage and loaded into BigQuery with all columns typed as `STRING` so malformed values never break ingestion.

## Steps Completed

### 1. Stage Sample CSV in Cloud Storage
Uploaded `orders_sample.csv` into the regional landing bucket:

```bash
gcloud storage cp data/orders_sample.csv gs://industrial-gist-325210-raw-landing/orders/
gcloud storage ls -l gs://industrial-gist-325210-raw-landing/orders/

### 2. Create `raw_staging` Dataset

```bash
bq --location=asia-south1 mk --dataset \
  --description="Raw landing zone staging tables" \
  industrial-gist-325210:raw_staging

### 3. Load Raw Table (`orders_raw`)

Loaded all 5 columns as `STRING` so edge cases (`-45.00`, `abc`, `invalid-date`, blank `order_id`, and duplicate rows) ingest cleanly:

```bash
bq load --location=asia-south1 \
  --source_format=CSV \
  --skip_leading_rows=1 \
  --replace \
  industrial-gist-325210:raw_staging.orders_raw \
  gs://industrial-gist-325210-raw-landing/orders/orders_sample.csv \
  order_id:STRING,customer_id:STRING,amount:STRING,order_date:STRING,status:STRING

### 4. Verify Ingested Rows

```bash
bq query --use_legacy_sql=false --location=asia-south1 \
  'SELECT * FROM `industrial-gist-325210.raw_staging.orders_raw`'

## Key Takeaways

- **Separation of concerns:** Keeping raw ingestion in `STRING` format decouples file loading from data cleaning.
- **Regional alignment:** Both the Cloud Storage bucket (`ASIA-SOUTH1`) and BigQuery dataset (`asia-south1`) reside in the same region to prevent cross-region transfer issues.
- **CLI flag ordering:** Global flags like `--location=asia-south1` must appear before the `bq` subcommand (`mk`, `load`, `query`).



#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="industrial-gist-325210"
LOCATION="asia-south1"
GCS_URI="gs://industrial-gist-325210-raw-landing/orders/messy_orders.csv"
RAW_DATASET="raw_staging"
CURATED_DATASET="curated_data"
RAW_TABLE="${RAW_DATASET}.orders_raw"
SQL_FILE="sql/curate_orders.sql"

log() {
  printf '[%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$1"
}

fail() {
  printf '[%s] ERROR: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
  exit 1
}

trap 'fail "Pipeline aborted unexpectedly at line ${LINENO}."' ERR

command -v gcloud >/dev/null 2>&1 || fail "gcloud CLI not found in PATH."
command -v bq >/dev/null 2>&1 || fail "bq CLI not found in PATH."
[[ -f "${SQL_FILE}" ]] || fail "SQL transformation file missing: ${SQL_FILE}"

log "Verifying source object in GCS: ${GCS_URI}"
gcloud storage ls "${GCS_URI}" >/dev/null 2>&1 || fail "Source CSV not found at ${GCS_URI}"

log "Ensuring datasets '${RAW_DATASET}' and '${CURATED_DATASET}' exist in ${LOCATION}..."
bq --project_id="${PROJECT_ID}" --location="${LOCATION}" mk -f --dataset "${RAW_DATASET}" >/dev/null
bq --project_id="${PROJECT_ID}" --location="${LOCATION}" mk -f --dataset "${CURATED_DATASET}" >/dev/null

log "Loading ${GCS_URI} into ${RAW_TABLE}..."
bq --project_id="${PROJECT_ID}" load \
  --source_format=CSV \
  --autodetect \
  --replace \
  "${RAW_TABLE}" \
  "${GCS_URI}"

log "Running curation SQL script: ${SQL_FILE}..."
bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false < "${SQL_FILE}"

log "Pipeline complete. Verifying row counts across layers:"
bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false --format=pretty '
SELECT "raw_staging.orders_raw" AS layer, COUNT(*) AS row_count
FROM `industrial-gist-325210.raw_staging.orders_raw`
UNION ALL
SELECT "curated_data.orders_clean" AS layer, COUNT(*) AS row_count
FROM `industrial-gist-325210.curated_data.orders_clean`
UNION ALL
SELECT "curated_data.orders_quarantine" AS layer, COUNT(*) AS row_count
FROM `industrial-gist-325210.curated_data.orders_quarantine`;
'

#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# BigQuery Orders Curation Pipeline
# Flow: GCS Wildcard CSVs -> BigQuery Raw Staging -> Curated & Quarantine Tables
# ==============================================================================

PROJECT_ID="industrial-gist-325210"
LOCATION="asia-south1"
GCS_URI="${1:-gs://industrial-gist-325210-raw-landing/orders/*.csv}"
RAW_DATASET="raw_staging"
CURATED_DATASET="curated_data"
RAW_TABLE="${RAW_DATASET}.orders_raw"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL_FILE="${SCRIPT_DIR}/sql/curate_orders.sql"

log() {
  printf '[%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$1"
}

fail() {
  printf '[%s] ERROR: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
  exit 1
}

trap 'fail "Pipeline aborted unexpectedly at line ${LINENO}."' ERR

# 1. Pre-flight checks
command -v gcloud >/dev/null 2>&1 || fail "gcloud CLI not found in PATH."
command -v bq >/dev/null 2>&1 || fail "bq CLI not found in PATH."
[[ -f "${SQL_FILE}" ]] || fail "SQL transformation file missing: ${SQL_FILE}"

log "Checking matching source objects in GCS: ${GCS_URI}"
MATCHED_FILES="$(gcloud storage ls "${GCS_URI}" 2>/dev/null || true)"
[[ -n "${MATCHED_FILES}" ]] || fail "No CSV files matched URI: ${GCS_URI}"

FILE_COUNT="$(printf '\%s\n' "${MATCHED_FILES}" | wc -l | tr -d ' ')"
log "Matched ${FILE_COUNT} CSV file(s):"
printf '%s\n' "${MATCHED_FILES}"

# 2. Ensure target datasets exist in ${LOCATION}
log "Ensuring datasets '${RAW_DATASET}' and '${CURATED_DATASET}' exist in${LOCATION}..."
bq --project_id="${PROJECT_ID}" --location="${LOCATION}" mk -f --dataset "${RAW_DATASET}" >/dev/null
bq --project_id="${PROJECT_ID}" --location="${LOCATION}" mk -f --dataset "${CURATED_DATASET}" >/dev/null

# 3. Load all matching raw CSVs into staging table (replaces active staging batch)
log "Loading ${GCS_URI} into${RAW_TABLE}..."
bq --project_id="${PROJECT_ID}" load \
  --source_format=CSV \
  --autodetect \
  --replace \
  "${RAW_TABLE}" \
  "${GCS_URI}"

# 4. Execute SQL curation & quarantine split
log "Running curation SQL script: ${SQL_FILE}..."
bq --project_id="${PROJECT_ID}" query --use_legacy_sql=false < "${SQL_FILE}"

# 5. Audit row counts across all three pipeline layers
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

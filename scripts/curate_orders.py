import subprocess
from google.cloud import bigquery
from google.oauth2.credentials import Credentials

PROJECT_ID = "industrial-gist-325210"
LOCATION = "asia-south1"


def get_cloudshell_client() -> bigquery.Client:
    token = subprocess.check_output(
        ["gcloud", "auth", "print-access-token"], text=True
    ).strip()
    creds = Credentials(token=token)
    return bigquery.Client(project=PROJECT_ID, location=LOCATION, credentials=creds)


def run_curation() -> None:
    client = get_cloudshell_client()

    dataset = bigquery.Dataset(f"{PROJECT_ID}.curated_data")
    dataset.location = LOCATION
    client.create_dataset(dataset, exists_ok=True)

    queries = {
        "orders_clean": f"""
            CREATE OR REPLACE TABLE `{PROJECT_ID}.curated_data.orders_clean` AS
            WITH normalized AS (
              SELECT
                TRIM(order_id) AS order_id,
                TRIM(customer_id) AS customer_id,
                SAFE_CAST(TRIM(amount) AS NUMERIC) AS amount,
                SAFE.PARSE_DATE('%Y-%m-%d', TRIM(order_date)) AS order_date,
                LOWER(TRIM(status)) AS status
              FROM `{PROJECT_ID}.raw_staging.orders_raw`
            ),
            deduped AS (
              SELECT *,
                ROW_NUMBER() OVER (
                  PARTITION BY order_id, customer_id, amount, order_date, status
                  ORDER BY order_id
                ) AS row_num
              FROM normalized
              WHERE order_id IS NOT NULL AND order_id != ''
                AND amount IS NOT NULL AND amount > 0
                AND order_date IS NOT NULL
            )
            SELECT order_id, customer_id, amount, order_date, status
            FROM deduped
            WHERE row_num = 1
        """,
        "orders_quarantine": f"""
            CREATE OR REPLACE TABLE `{PROJECT_ID}.curated_data.orders_quarantine` AS
            SELECT *,
              CASE
                WHEN TRIM(order_id) IS NULL OR TRIM(order_id) = '' THEN 'missing_order_id'
                WHEN SAFE_CAST(TRIM(amount) AS NUMERIC) IS NULL OR SAFE_CAST(TRIM(amount) AS NUMERIC) <= 0 THEN 'invalid_amount'
                WHEN SAFE.PARSE_DATE('%Y-%m-%d', TRIM(order_date)) IS NULL THEN 'invalid_order_date'
                ELSE 'other_validation_failure'
              END AS quarantine_reason,
              CURRENT_TIMESTAMP() AS quarantined_at
            FROM `{PROJECT_ID}.raw_staging.orders_raw`
            WHERE TRIM(order_id) IS NULL OR TRIM(order_id) = ''
               OR SAFE_CAST(TRIM(amount) AS NUMERIC) IS NULL OR SAFE_CAST(TRIM(amount) AS NUMERIC) <= 0
               OR SAFE.PARSE_DATE('%Y-%m-%d', TRIM(order_date)) IS NULL
        """,
    }

    for table_name, sql in queries.items():
        client.query(sql).result()
        table = client.get_table(f"{PROJECT_ID}.curated_data.{table_name}")
        print(f"curated_data.{table_name}: {table.num_rows} rows")


if __name__ == "__main__":
    run_curation()

-- Step A: Normalize fields and assign per-order_id rank (prioritizing valid rows)
CREATE OR REPLACE TEMP TABLE normalized_orders AS
WITH parsed AS (
  SELECT
    order_id,
    TRIM(customer_name) AS customer_name,
    order_date AS raw_order_date,
    COALESCE(
      SAFE.PARSE_DATE("%Y-%m-%d", TRIM(order_date)),
      SAFE.PARSE_DATE("%Y/%m/%d", TRIM(order_date)),
      SAFE.PARSE_DATE("%d/%m/%Y", TRIM(order_date)),
      SAFE.PARSE_DATE("%d-%m-%Y", TRIM(order_date))
    ) AS parsed_order_date,
    amount AS raw_amount,
    SAFE_CAST(
      NULLIF(
        REGEXP_REPLACE(UPPER(TRIM(amount)), r"[$, ]", ""),
        ""
      ) AS NUMERIC
    ) AS parsed_amount,
    UPPER(TRIM(status)) AS normalized_status
  FROM `industrial-gist-325210.raw_staging.orders_raw`
)
SELECT
  *,
  ROW_NUMBER() OVER (
    PARTITION BY order_id
    ORDER BY
      CASE
        WHEN parsed_order_date IS NOT NULL
         AND parsed_amount IS NOT NULL
         AND parsed_amount >= 0
         AND normalized_status IN ("PAID", "PENDING", "REFUNDED")
        THEN 0
        ELSE 1
      END,
      parsed_order_date DESC NULLS LAST,
      customer_name ASC
  ) AS row_num
FROM parsed;

-- Step B: Write valid, unique records to curated_data.orders_clean
CREATE OR REPLACE TABLE `industrial-gist-325210.curated_data.orders_clean` AS
SELECT
  order_id,
  customer_name,
  parsed_order_date AS order_date,
  parsed_amount AS amount,
  normalized_status AS status,
  CURRENT_TIMESTAMP() AS curated_at
FROM normalized_orders
WHERE order_id IS NOT NULL
  AND row_num = 1
  AND parsed_order_date IS NOT NULL
  AND parsed_amount IS NOT NULL
  AND parsed_amount >= 0
  AND normalized_status IN ("PAID", "PENDING", "REFUNDED");

-- Step C: Isolate invalid rows and duplicate order_ids into curated_data.orders_quarantine
CREATE OR REPLACE TABLE `industrial-gist-325210.curated_data.orders_quarantine` AS
SELECT
  order_id,
  customer_name,
  raw_order_date,
  raw_amount,
  normalized_status AS status,
  ARRAY_TO_STRING(
    ARRAY(
      SELECT reason FROM UNNEST([
        IF(order_id IS NULL, "MISSING_ORDER_ID", NULL),
        IF(order_id IS NOT NULL AND row_num > 1, "DUPLICATE_ORDER_ID", NULL),
        IF(parsed_order_date IS NULL, "INVALID_OR_NULL_DATE", NULL),
        IF(parsed_amount IS NULL OR parsed_amount < 0, "INVALID_OR_NULL_AMOUNT", NULL),
        IF(normalized_status NOT IN ("PAID", "PENDING", "REFUNDED") OR normalized_status IS NULL, "INVALID_STATUS", NULL)
      ]) AS reason
      WHERE reason IS NOT NULL
    ),
    "; "
  ) AS quarantine_reason,
  CURRENT_TIMESTAMP() AS quarantined_at
FROM normalized_orders
WHERE order_id IS NULL
   OR row_num > 1
   OR parsed_order_date IS NULL
   OR parsed_amount IS NULL
   OR parsed_amount < 0
   OR normalized_status NOT IN ("PAID", "PENDING", "REFUNDED")
   OR normalized_status IS NULL;

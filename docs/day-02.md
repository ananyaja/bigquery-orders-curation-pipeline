# Day 02 — Curated Layer, Quarantine Isolation & Python Runner

## Objective
Transform raw `STRING` records from `raw_staging.orders_raw` into a separate `curated_data` dataset with enforced data types, exact deduplication, and explicit quarantine tracking for invalid records—automated via Python (`google-cloud-bigquery`).

## Transformation Rules

1. **Type Casting & Normalization (`orders_clean`):**
   * `TRIM()` whitespace across all text fields and normalize `status` with `LOWER()`.
   * Cast `amount` using `SAFE_CAST(... AS NUMERIC)` and require `amount > 0`.
   * Parse `order_date` using `SAFE.PARSE_DATE('%Y-%m-%d', ...)`.
   * Require non-empty `order_id`.
   * Deduplicate exact matches using `ROW_NUMBER() OVER (PARTITION BY order_id, customer_id, amount, order_date, status ORDER BY order_id)`.

2. **Rejection Tracking (`orders_quarantine`):**
   * Route rows failing `order_id`, `amount`, or `order_date` validation into `curated_data.orders_quarantine`.
   * Tag each rejected row with `quarantine_reason` (`missing_order_id`, `invalid_amount`, `invalid_order_date`) and `quarantined_at` (`CURRENT_TIMESTAMP()`).

## Execution & Verification

Run the Python curation script from the repository root:


```bash
python3 scripts/curate_orders.py
```

Expected output:



```text
curated_data.orders_clean: 2 rows
curated_data.orders_quarantine: 3 rows
```

Row accounting across layers (`6` raw rows total):

- **2 rows** promoted to `curated_data.orders_clean` (`ORD-1001`, `ORD-1002`).
- **3 rows** isolated in `curated_data.orders_quarantine` (`ORD-1003` negative amount, blank `order_id`, `ORD-1005` invalid amount/date).
- **1 row** removed as an exact duplicate of `ORD-1002`.

## Key Takeaways

- **Serverless execution model:** SQL is a declarative query language; BigQuery is the serverless engine executing those queries without exposing underlying CPU or memory instances, while Python acts as a repeatable orchestration wrapper.
- **Cloud Shell authentication:** Using `gcloud auth print-access-token` with `google.oauth2.credentials.Credentials` allows Python scripts in Cloud Shell to authenticate cleanly without triggering browser OAuth loops.

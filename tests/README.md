# Phase 5 — Olist Data Quality Checks

The [data quality SQL script](./data_quality_checks.sql) validates the Olist data warehouse after a full refresh. It checks whether Bronze matches the source CSV baseline, whether Silver transformations preserve the expected rules, and whether published Gold facts reconcile to Silver and link to their dimensions.

## Run in SSMS

1. Open `tests/data_quality_checks.sql` and select the `olist_dwh` database.
2. After a full refresh, leave `@Scope = 'ALL'` and `@FailOnViolation = 0`. To investigate one layer, use the relevant scope from the table below.
3. Execute the script. **A successfully completed query with zero rows means the selected checks passed.** A returned row gives the `check_id`, `object_name`, and `detail`. A SQL execution error means the run did not complete.

## Check catalogue

| ID | Scope | Pass criteria |
| --- | --- | --- |
| 1 | `BRONZE` | All nine Bronze table counts match their verified CSV record counts. |
| 2 | `SILVER` | Each `review_id` occurs at most once in `silver.order_reviews`. |
| 3 | `SILVER` | `silver.vw_geolocation_by_zip` has a non-null `zip_code_prefix` and at most one row for each ZIP prefix. |
| 4 | `DIMENSIONS` | Each Gold dimension has a key mapping and its regular rows have non-null business keys. |
| 5 | `DIMENSIONS` | Surrogate keys in each mapped dimension are unique and non-null. |
| 6 | `FACTS` | Every checked foreign key in the published facts resolves to a dimension row. Null keys and orphan keys are flagged. |
| 7 | `FACTS` | The sum of `gold.fact_sales.price` equals the sum of `silver.order_items.price`. |
| 8 | `FACTS` | The sum of `gold.fact_payments.payment_value` equals the sum of `silver.order_payments.payment_value`. |
| 9 | `DIMENSIONS` | Every regular `customer_unique_id` in `gold.dim_customer` has exactly one row with `is_current = 1`. |
| 10 | `SILVER` | No row in `silver.order_items` has a negative `price` or `freight_value`. |

The seeded unknown member (`-1`) is exempt from the business-key and current-customer checks. A fact containing `-1` passes the foreign-key check only if its dimension contains the corresponding unknown member.

## Bronze source baseline

| Bronze table | Expected CSV records |
| --- | ---: |
| `bronze.customers` | 99,441 |
| `bronze.geolocation` | 1,000,163 |
| `bronze.order_items` | 112,650 |
| `bronze.order_payments` | 103,886 |
| `bronze.order_reviews` | 99,224 |
| `bronze.orders` | 99,441 |
| `bronze.products` | 32,951 |
| `bronze.sellers` | 3,095 |
| `bronze.product_category_name_translation` | 71 |

The script compares SQL counts to the stored baseline. When replacing the source extract, use a CSV parser such as Python’s `csv.reader` to count records, exclude the header, and update the expected counts in the script. Review comments can contain quoted line breaks, so a physical line count can overstate the number of review records.

## SSIS master package

In `00_master.dtsx`, place each Execute SQL Task immediately after its child package on the success path. Start the batch before Bronze and run `Mark_batch_succeeded` only after the final quality task succeeds.

| Child package | Execute SQL Task | `@Scope` |
| --- | --- | --- |
| `01_bronze_load.dtsx` | `Check_Bronze_Quality` | `BRONZE` |
| `02_silver_transform.dtsx` | `Check_Silver_Quality` | `SILVER` |
| `03_gold_dimensions.dtsx` | `Check_Gold_Dimensions` | `DIMENSIONS` |
| `04_gold_facts.dtsx` | `Check_Gold_Facts` | `FACTS` |

Use the `olist_dwh` connection, **Direct input** for the SQL source, **None** for the result set, and `@FailOnViolation = 1`. If any check in the selected scope fails, the task raises SQL error `51001` with the first violation. Rerun that scope in SSMS with `@FailOnViolation = 0` to see all violations.

Keep the staging-to-Silver row-count checks and sales-grain check in `04_gold_facts.dtsx` before `Publish_gold_facts`. They validate the staged load before publication. The master's `Check_Gold_Facts` task checks the published tables before the success audit update.

## Maintain the checks

- Confirm the `@Dimensions` and `@FactKeys` entries against the Gold DDL when adding or renaming keys. Check each fact's date column in particular. The script discovers declared single-column Gold fact-to-dimension foreign keys. Add any relationships that exist only in SSIS lookups to `@FactKeys`.
- If the script is pasted into SSIS as direct input, apply future SQL changes to the affected tasks and preserve their scope and failure settings.
- Record validation evidence from the completed run. Capture the `batch_id` and status from `etl.batch_log` and the SSMS results for the quality checks.

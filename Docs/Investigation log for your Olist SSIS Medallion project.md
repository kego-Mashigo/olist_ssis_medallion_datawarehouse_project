# Olist E-commerce Data Warehouse — Investigations by Phase

This log records issues identified during the SQL Server Integration Services (SSIS) Medallion project, how they were investigated, and the evidence used to verify each outcome.

## Phase 1 — Bronze Record-Count Verification

### Verification method

Source records were counted using Python’s `csv.reader` with UTF-8 decoding and `newline=""`. The header was excluded from each count. Each CSV total was then compared with the SQL `COUNT(*)` result for its corresponding Bronze table.

**Acceptance criterion.** Each Bronze table must contain the same number of records as its source CSV.

**Result — PASS.** All nine Bronze tables matched their corresponding source CSV record counts. The table below shows the results for the two datasets investigated in detail.

| Bronze table | CSV records | Bronze rows | Difference |
| --- | ---: | ---: | ---: |
| `bronze.orders` after reload | 99,441 | 99,441 | 0 |
| `bronze.order_reviews` | 99,224 | 99,224 | 0 |

### Investigation 1 — Orders row-count mismatch

- **Finding.** `bronze.orders` initially contained 298,323 rows against 99,441 source records, a difference of 198,882 rows.
- **Corrective action.** The Bronze orders table was truncated and the orders load was run once.
- **Verification.** The SQL count after the reload returned 99,441 rows, matching the CSV count.

### Investigation 2 — Multiline review comments

- **Finding.** Quoted review comments can contain line breaks, so a single CSV record may span several physical lines.
- **Verification method.** Python’s CSV parser kept each quoted multiline field within its original record. This allowed a record-level comparison against the Bronze table.
- **Verification.** The parser returned 99,224 source records, matching the 99,224 rows in `bronze.order_reviews`.

## Phase 2 — Silver Cleansing and Validation

### Verification method

Review the outputs of `02_silver_transform.dtsx` in SSMS. Compare rows read, loaded, rejected and marked as duplicates in `etl.load_log` where those counts are captured. Use `etl.error_rows` to investigate redirected records and check the review and ZIP lookup grains directly in Silver.

**Acceptance criterion.** Curated fields use the expected types and standardised values, rejected records have traceable error details, each review ID occurs at most once, and the geography lookup returns at most one non-null row per ZIP prefix.

### Investigation 1 — Review duplicates and invalid records

- **Finding.** The 99,224 Bronze review records are the input to the Silver load. Duplicate review IDs can occur, and the input count alone cannot validate the curated output.
- **Corrective action.** Rank rows by cleaned review ID and latest answer timestamp, retain the first row, and log duplicate counts. Redirect validation failures to the error table and preserve review comment text.
- **Verification.** The Silver quality script groups by `review_id` and flags any count above one. The review load log records duplicate counts. Final batch-level counts were not captured in this log.

### Investigation 2 — ZIP lookup, missing translations and payment types

- **Finding.** Multiple geolocation records can share a ZIP prefix. Two product category keys needed translation entries, and the source used `not_defined` as a payment type.
- **Corrective action.** Standardise ZIP prefixes, validate coordinates and use `silver.vw_geolocation_by_zip` for a single lookup row per ZIP. Supplement the translations for `pc_gamer` and `portateis_cozinha_e_preparadores_de_alimentos`, use `Unknown` where a translation is unavailable and map `not_defined` payments to `Unknown`.
- **Verification.** The lineage records the implemented mappings. The Silver quality script flags duplicate or null ZIP lookup keys. Translation and payment-type result counts were not captured in this log.

## Phase 3 — Gold Dimensions and Lookup Keys

### Verification method

Review `03_gold_dimensions.dtsx` and compare Gold surrogate and business keys with their Silver sources. Check the date range, the seeded unknown members and the current-row count for each customer business key.

**Acceptance criterion.** Each dimension has unique, non-null surrogate keys. Regular members have valid business keys, each regular customer has exactly one current version, and the applicable dimensions contain the `-1` member used by fact lookups.

### Investigation — Customer history and unmatched lookups

- **Finding.** A customer can have multiple historical versions under one `customer_unique_id`. A fact lookup also needs a valid key when its source value has no dimension match.
- **Corrective action.** Use SCD Type 2 fields `valid_from`, `valid_to` and `is_current` for customer history. Resolve the customer version using the applicable effective period and seed `-1` unknown members. Generate the date dimension for 2016-01-01 through 2019-12-31.
- **Verification.** The lineage documents the effective-period lookup, calendar range and unknown members. The quality script checks mapped keys and counts current customer rows. Dimension query outputs and effective-period test results were not captured in this log.

## Phase 4 — Gold Facts and Publication

### Verification method

Compare each ETL staging table with its Silver source by row count. Check the sales staging grain before publishing and review the fact-to-dimension references after publishing.

**Acceptance criterion.** Sales, payments and reviews staging counts match their corresponding Silver inputs. Sales staging has one row per `(order_id, order_item_id)`. The declared payment grain is one row per `(order_id, payment_sequential)` and the review grain is one row per `review_id`.

### Investigation — Empty staging and missing lookup columns

- **Finding.** Fact staging was initially empty during troubleshooting. In the sales data flow, `customer_key_lookup` was missing from the Union All editor.
- **Corrective action.** Refresh the Union All metadata, complete the destination column mappings and add the product and seller lookups. Route unmatched lookups to the seeded `-1` members. Apply the pre-publication checks in `04_gold_facts.dtsx`.
- **Verification.** The final fact count check was reported as successful. The publication checks raise errors `50010`–`50012` for staging count mismatches and `50013` for duplicate sales item keys. The individual counts and separate payment and review grain check results were not captured in this log.

## Phase 5 — Master Package Audit and Data Quality Gates

### Verification method

Run `data_quality_checks.sql` against `olist_dwh` and inspect the corresponding `batch_id` in `etl.batch_log`. Trace package row counts in `etl.load_log` and use `etl.error_rows` for rejected records.

**Acceptance criterion.** A completed all-scope check returns zero violation rows in SSMS. In SSIS, a violation fails the scoped check, and the success status is recorded only after the final quality gate passes.

### Investigation — Batch closure and published data checks

- **Finding.** The audit showed a `RUNNING` status during testing. Batch closure needed to record the final status and end timestamp after the package sequence and quality checks.
- **Corrective action.** Start the batch in `00_master.dtsx`, pass its ID to the child packages through `p_BatchID` and run `Mark_batch_succeeded` after the final quality gate. Use `@FailOnViolation = 1` in SSIS so a failed scoped check raises error `51001`.
- **Verification.** The quality script covers the Bronze baseline, selected Silver rules, dimension keys, current customer rows, published fact references and Silver-to-Gold sales and payment amount reconciliation. The success-task SQL was updated and the audit record was inspected in SSMS. The completed batch ID and all-scope violation output were not captured in this log.

## Phase 6 — Analytics Queries and Reporting Grain

### Verification method

Review the eight outputs defined in `06_analytics_queries.sql` against their source grains and field mappings. Check the result sets in SSMS after a successful Gold refresh.

**Acceptance criterion.** Revenue uses item price before freight in BRL. Payments use recorded payment amounts. Orders are counted once at the appropriate reporting grain, and delivery timing compares eligible orders using actual and promised calendar dates.

### Investigation — Double counting across sales, payments and reviews

- **Finding.** A single order can have multiple items, payment lines and reviews. Joining those detail rows directly by `order_id` can multiply amounts and give multi-item orders extra weight in delivery or review metrics.
- **Corrective action.** Calculate item revenue and payment amounts from their respective fact tables. Use distinct order counts, reduce delivery data to order or order-route grain as required, average valid review scores at order grain before combining them with delivery or seller data, and identify repeat customers using `customer_unique_id` across historical versions.
- **Verification.** The SQL defines eight outputs covering monthly sales and orders, product categories, seller revenue and reviews, late deliveries, delivery routes, payment mix, repeat customers and review scores by delivery timing. The saved query logic was reviewed. SSMS results and confirmation of the deployment-specific column mappings were not captured in this log.

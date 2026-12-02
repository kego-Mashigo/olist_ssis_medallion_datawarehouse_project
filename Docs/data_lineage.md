# Olist Data Lineage

Database `olist_dwh` · SQL Server and SSIS

The warehouse loads nine Olist CSV files, applies validation and standardisation in Silver, and publishes facts and dimensions for reporting. See the [data dictionary](data_dictionary.md) for grain, keys and column types, the [architecture diagram](architecture.png) for the warehouse layers, and the [SSIS flow](ssis_flow.png) for the package layout.

## SSIS execution order

`00_master.dtsx` starts the batch and passes its identifier to the child packages through `p_BatchID`. The master records the final batch status after package execution and the configured quality checks.

| Order | Package | Inputs | Outputs |
| --- | --- | --- | --- |
| 1 | `01_bronze_load.dtsx` | Nine source CSV files | Raw Bronze tables and load metadata |
| 2 | `02_silver_transform.dtsx` | Bronze tables | Curated Silver tables, load counts and captured rejects |
| 3 | `03_gold_dimensions.dtsx` | Curated Silver attributes and generated calendar dates | Gold dimensions, including unknown members |
| 4 | `04_gold_facts.dtsx` | Silver transactions and Gold dimension lookups | ETL fact staging, followed by published Gold facts |

## CSV to Bronze to Silver

Bronze preserves incoming fields as text and records `dwh_load_ts`, `dwh_source_file` and `dwh_batch_id`. The Bronze counts below are the reconciled source baseline, excluding CSV headers. Silver refreshes the curated tables from Bronze.

| Source CSV | Bronze table | Baseline rows | Silver target | Transformation |
| --- | --- | ---: | --- | --- |
| `olist_customers_dataset.csv` | `bronze.customers` | 99,441 | `silver.customers` | Trim identifiers, apply case rules to text, pad ZIP prefixes and retain the source row payload. |
| `olist_geolocation_dataset.csv` | `bronze.geolocation` | 1,000,163 | `silver.geolocation` → `silver.vw_geolocation_by_zip` | Validate coordinate ranges, standardise city and ZIP fields, and provide one lookup row per ZIP. |
| `olist_order_items_dataset.csv` | `bronze.order_items` | 112,650 | `silver.order_items` | Type item sequence, shipping deadline and amounts. Derive `total_item_value = price + freight_value`. |
| `olist_order_payments_dataset.csv` | `bronze.order_payments` | 103,886 | `silver.order_payments` | Type sequence, installment count and payment amount. Standardise payment type, mapping `not_defined` to `Unknown`. |
| `olist_order_reviews_dataset.csv` | `bronze.order_reviews` | 99,224 | `silver.order_reviews` | Preserve comment text, type review dates and score, and retain the latest answer timestamp per review ID. |
| `olist_orders_dataset.csv` | `bronze.orders` | 99,441 | `silver.orders` | Type lifecycle timestamps, standardise order status and derive `is_delivered`. |
| `olist_products_dataset.csv` | `bronze.products` | 32,951 | `silver.products` | Type product attributes, correct the source length-field spellings and look up the English category. Use `Unknown` when the translation is unavailable. |
| `olist_sellers_dataset.csv` | `bronze.sellers` | 3,095 | `silver.sellers` | Clean identifiers and location labels. Validate ZIP prefixes before loading. |
| `product_category_name_translation.csv` | `bronze.product_category_name_translation` | 71 | `silver.category_translation` | Trim category keys and English labels. Supplement the lookup for `pc_gamer` and `portateis_cozinha_e_preparadores_de_alimentos`. |

The orders load initially returned 298,323 Bronze rows and reconciled to 99,441 after a truncate and single reload. Review counts were checked with Python's CSV parser because quoted comments can span physical lines. The 99,224 Bronze review rows are the input count before Silver deduplication.

## Silver to Gold dimensions

| Gold target | Input | Key derivation or lookup |
| --- | --- | --- |
| `gold.dim_date` | Generated calendar | Generate dates from 2016-01-01 through 2019-12-31 and derive `date_key` as YYYYMMDD. |
| `gold.dim_geography` | `silver.vw_geolocation_by_zip` | Use the standardised ZIP prefix to identify a geography member. |
| `gold.dim_customer` | `silver.customers` and `gold.dim_geography` | Identify the customer by `customer_unique_id`, resolve geography by ZIP and preserve history using `valid_from`, `valid_to` and `is_current` (SCD Type 2). |
| `gold.dim_seller` | `silver.sellers` and `gold.dim_geography` | Identify sellers by `seller_id` and resolve geography by ZIP. |
| `gold.dim_product` | `silver.products`, enriched by `silver.category_translation` | Identify products by `product_id` and carry Portuguese and English category attributes. |
| `gold.dim_order_status` | `silver.orders` | Load distinct standardised order statuses. |
| `gold.dim_payment_type` | `silver.order_payments` | Load distinct standardised payment types. |

## Silver to Gold facts

| Silver inputs | Staging → Published fact | Grain and key lineage |
| --- | --- | --- |
| `silver.order_items` joined to `silver.orders` by `order_id` | `etl.stage_fact_sales` → `gold.fact_sales` | One row per `(order_id, order_item_id)`. Item supplies product, seller and amounts. The order supplies purchase date, customer, status and delivery context. |
| `silver.order_payments` enriched from `silver.orders` by `order_id` | `etl.stage_fact_payments` → `gold.fact_payments` | One row per `(order_id, payment_sequential)`. Payment supplies type, installments and amount. The order supplies purchase date and customer context. |
| `silver.order_reviews` enriched from `silver.orders` by `order_id` | `etl.stage_fact_reviews` → `gold.fact_reviews` | One row per `review_id`. The review supplies score and review timestamps. The related order supplies customer context. |

The customer lookup follows `silver.orders.customer_id` → `silver.customers.customer_id` → `customer_unique_id`. Gold resolves the customer version using the applicable effective period. Unmatched dimension lookups use the corresponding `-1` member. Sales date lineage is the order purchase date. Confirm the exact date lookup expression for reviews in `04_gold_facts.dtsx` before using `gold.fact_reviews.date_key` for date-based reporting.

## Audit and quality checks

| Evidence | What it traces |
| --- | --- |
| `etl.batch_log` | Batch ID, start and end timestamps, and status. |
| `etl.load_log` | Source and destination, package name and available counts for rows read, loaded, rejected and classified as duplicates. |
| `etl.error_rows` | Captured rejected rows, source keys, validation stage, error details and raw payload where available. |
| `Publish_gold_facts` | Compares each fact staging count to its Silver input and checks the sales item grain before publishing. |
| `data_quality_checks.sql` | Checks the Bronze row baseline, selected Silver grains, dimensions and customer history, fact-to-dimension references, and Silver-to-Gold amount reconciliation. |

## Gold to Phase 6 analytics

| Output | Source and calculation |
| --- | --- |
| Monthly revenue and orders | `gold.fact_sales` + `gold.dim_date`. Sum item `price` and count distinct orders by purchase month. |
| Top product categories | `gold.fact_sales` + `gold.dim_product`. Sum item `price` by known English category. |
| Top sellers and review scores | `gold.fact_sales` + `gold.dim_seller` + `gold.fact_reviews`. Rank sellers by item revenue and average order scores once per participating seller and order. |
| Late deliveries and delivery routes | Join sales to `silver.orders` for actual and promised dates and use geography dimensions for customer and seller state. Reduce item rows to the relevant order or order-route grain. |
| Payment mix and installments | `gold.fact_payments` + `gold.dim_payment_type`. Sum payment amount and average installment count at payment-line grain. |
| Repeat customer rate | `gold.fact_sales` + `gold.dim_customer`. Count distinct orders per durable `customer_unique_id`. |
| Review score by delivery timing | Join order-level delivery timing to reviews averaged at order grain. An order is late when its actual delivery calendar date falls after the promised date. |

The Phase 6 revenue queries use item price in BRL. Payment amounts and item amounts are recorded at different grains. Aggregate each fact to order grain before combining measures across facts.

The mappings follow the project implementation notes, reference DDL and analytics SQL. The exact SSIS lookup expressions and deployed schema can be confirmed against the package and SSMS.

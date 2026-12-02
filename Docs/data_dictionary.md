# Olist Data Dictionary

Database `olist_dwh` · SQL Server and SSIS

This reference describes tables, column types, keys and row grain across Bronze, Silver, Gold and ETL. It follows the project scripts `02_bronze_ddl.sql` through `05_etl_audit_ddl.sql`, which were reconstructed from implementation records. Use SSMS-generated DDL to confirm the deployed types, lengths, constraints and view definition.

See [Data lineage](data_lineage.md) for source-to-target mappings and the [Gold star schema](star_schema.png) for dimension relationships.

## Conventions

- **Grain** means what one row represents. **PK** means primary key. **FK** means foreign key.
- Bronze source fields are nullable text. Names retain source spellings such as `product_name_lenght`. Silver standardises names and converts validated values to their working types.
- Monetary amounts are in Brazilian reais (BRL). `price` is the item amount, `freight_value` is the item freight charge and `total_item_value` is their sum. `payment_value` is the amount recorded on a payment line.
- `customer_id` links an order to its source customer record. `customer_unique_id` identifies the customer across orders and underpins Gold customer history.
- Postal code prefixes are text to preserve leading zeros. Valid review scores range from 1 to 5.
- Gold uses `-1` for unknown dimension members. A nullable field can also represent an unavailable value, such as an actual delivery date on an undelivered order.

## Bronze source tables

### `bronze.customers`

One source customer record per customer ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `customer_id` | `NVARCHAR(50)` | Yes | Source customer identifier used on the order. |
| `customer_unique_id` | `NVARCHAR(50)` | Yes | Durable customer identifier across orders. |
| `customer_zip_code_prefix` | `NVARCHAR(50)` | Yes | Customer zip code prefix. |
| `customer_city` | `NVARCHAR(255)` | Yes | Customer city. |
| `customer_state` | `NVARCHAR(50)` | Yes | Customer state. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.geolocation`

One geolocation observation. A ZIP prefix can occur multiple times.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `geolocation_zip_code_prefix` | `NVARCHAR(50)` | Yes | Geolocation zip code prefix. |
| `geolocation_lat` | `NVARCHAR(100)` | Yes | Geolocation lat. |
| `geolocation_lng` | `NVARCHAR(100)` | Yes | Geolocation lng. |
| `geolocation_city` | `NVARCHAR(255)` | Yes | Geolocation city. |
| `geolocation_state` | `NVARCHAR(50)` | Yes | Geolocation state. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.order_items`

One item line per order ID and item sequence.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(50)` | Yes | Order id. |
| `order_item_id` | `NVARCHAR(50)` | Yes | Item sequence within the order. |
| `product_id` | `NVARCHAR(50)` | Yes | Product id. |
| `seller_id` | `NVARCHAR(50)` | Yes | Seller id. |
| `shipping_limit_date` | `NVARCHAR(100)` | Yes | Seller shipment deadline for the item. |
| `price` | `NVARCHAR(100)` | Yes | Item amount in BRL, excluding freight. |
| `freight_value` | `NVARCHAR(100)` | Yes | Item freight charge in BRL. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.order_payments`

One payment line per order ID and payment sequence.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(50)` | Yes | Order id. |
| `payment_sequential` | `NVARCHAR(50)` | Yes | Payment sequence within the order. |
| `payment_type` | `NVARCHAR(100)` | Yes | Payment type. |
| `payment_installments` | `NVARCHAR(50)` | Yes | Number of installments on the payment line. |
| `payment_value` | `NVARCHAR(100)` | Yes | Recorded payment line amount in BRL. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.order_reviews`

One submitted review record. Silver retains one row per review ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `review_id` | `NVARCHAR(50)` | Yes | Review id. |
| `order_id` | `NVARCHAR(50)` | Yes | Order id. |
| `review_score` | `NVARCHAR(50)` | Yes | Customer rating on a 1–5 scale. |
| `review_comment_title` | `NVARCHAR(MAX)` | Yes | Review comment title. |
| `review_comment_message` | `NVARCHAR(MAX)` | Yes | Review comment message. |
| `review_creation_date` | `NVARCHAR(100)` | Yes | Timestamp when the review request was created. |
| `review_answer_timestamp` | `NVARCHAR(100)` | Yes | Timestamp when the customer answered the review. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.orders`

One order per order ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(50)` | Yes | Order id. |
| `customer_id` | `NVARCHAR(50)` | Yes | Source customer identifier used on the order. |
| `order_status` | `NVARCHAR(100)` | Yes | Order status. |
| `order_purchase_timestamp` | `NVARCHAR(100)` | Yes | Timestamp when the order was placed. |
| `order_approved_at` | `NVARCHAR(100)` | Yes | Timestamp when the order was approved. |
| `order_delivered_carrier_date` | `NVARCHAR(100)` | Yes | Timestamp when the order was handed to the carrier. |
| `order_delivered_customer_date` | `NVARCHAR(100)` | Yes | Timestamp when the customer received the order. |
| `order_estimated_delivery_date` | `NVARCHAR(100)` | Yes | Promised delivery date. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.products`

One product per product ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `product_id` | `NVARCHAR(50)` | Yes | Product id. |
| `product_category_name` | `NVARCHAR(255)` | Yes | Product category name. |
| `product_name_lenght` | `NVARCHAR(50)` | Yes | Product name lenght. |
| `product_description_lenght` | `NVARCHAR(50)` | Yes | Product description lenght. |
| `product_photos_qty` | `NVARCHAR(50)` | Yes | Product photos qty. |
| `product_weight_g` | `NVARCHAR(50)` | Yes | Product weight g. |
| `product_length_cm` | `NVARCHAR(50)` | Yes | Product length cm. |
| `product_height_cm` | `NVARCHAR(50)` | Yes | Product height cm. |
| `product_width_cm` | `NVARCHAR(50)` | Yes | Product width cm. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.sellers`

One seller per seller ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `seller_id` | `NVARCHAR(50)` | Yes | Seller id. |
| `seller_zip_code_prefix` | `NVARCHAR(50)` | Yes | Seller zip code prefix. |
| `seller_city` | `NVARCHAR(100)` | Yes | Seller city. |
| `seller_state` | `NVARCHAR(50)` | Yes | Seller state. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

### `bronze.product_category_name_translation`

One source translation entry per Portuguese category.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `product_category_name` | `NVARCHAR(255)` | Yes | Product category name. |
| `product_category_name_english` | `NVARCHAR(255)` | Yes | Product category name english. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |
| `dwh_source_file` | `NVARCHAR(260)` | Yes | Name of the originating file. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |

## Silver curated tables

### `silver.customers`

One source customer record per customer ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `customer_id` | `NVARCHAR(32)` | No | PK · Source customer identifier used on the order. |
| `customer_unique_id` | `NVARCHAR(32)` | No | Durable customer identifier across orders. |
| `customer_zip_code_prefix` | `NVARCHAR(5)` | No | Customer zip code prefix. |
| `customer_city` | `NVARCHAR(100)` | No | Customer city. |
| `customer_state` | `NVARCHAR(2)` | No | Customer state. |
| `raw_row` | `NVARCHAR(MAX)` | Yes | Original row payload retained for investigation. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.geolocation`

One geolocation observation. A ZIP prefix can occur multiple times.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `zip_code_prefix` | `NVARCHAR(5)` | No | Zip code prefix. |
| `latitude` | `DECIMAL(10,7)` | No | Latitude. |
| `longitude` | `DECIMAL(10,7)` | No | Longitude. |
| `city` | `NVARCHAR(100)` | No | City. |
| `state` | `NVARCHAR(2)` | No | State. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.orders`

One order per order ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(32)` | No | PK · Order id. |
| `customer_id` | `NVARCHAR(32)` | No | Source customer identifier used on the order. |
| `order_status` | `NVARCHAR(50)` | No | Order status. |
| `order_purchase_timestamp` | `DATETIME2` | No | Timestamp when the order was placed. |
| `order_approved_at` | `DATETIME2` | Yes | Timestamp when the order was approved. |
| `order_delivered_carrier_date` | `DATETIME2` | Yes | Timestamp when the order was handed to the carrier. |
| `order_delivered_customer_date` | `DATETIME2` | Yes | Timestamp when the customer received the order. |
| `order_estimated_delivery_date` | `DATETIME2` | Yes | Promised delivery date. |
| `is_delivered` | `BIT` | No | Flag for delivered order status. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.order_items`

One item line per order ID and item sequence.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(32)` | No | PK · Order id. |
| `order_item_id` | `INT` | No | PK · Item sequence within the order. |
| `product_id` | `NVARCHAR(32)` | No | Product id. |
| `seller_id` | `NVARCHAR(32)` | No | Seller id. |
| `shipping_limit_date` | `DATETIME2` | Yes | Seller shipment deadline for the item. |
| `price` | `DECIMAL(10,2)` | No | Item amount in BRL, excluding freight. |
| `freight_value` | `DECIMAL(10,2)` | No | Item freight charge in BRL. |
| `total_item_value` | `DECIMAL(12,2)` | No | Item amount plus freight in BRL. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.order_payments`

One payment line per order ID and payment sequence.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(32)` | No | PK · Order id. |
| `payment_sequential` | `INT` | No | PK · Payment sequence within the order. |
| `payment_type` | `NVARCHAR(50)` | No | Payment type. |
| `payment_installments` | `INT` | Yes | Number of installments on the payment line. |
| `payment_value` | `DECIMAL(10,2)` | No | Recorded payment line amount in BRL. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.order_reviews`

One submitted review record. Silver retains one row per review ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `review_id` | `NVARCHAR(32)` | No | PK · Review id. |
| `order_id` | `NVARCHAR(32)` | No | Order id. |
| `review_score` | `TINYINT` | No | Customer rating on a 1–5 scale. |
| `review_comment_title` | `NVARCHAR(MAX)` | Yes | Review comment title. |
| `review_comment_message` | `NVARCHAR(MAX)` | Yes | Review comment message. |
| `review_creation_date` | `DATETIME2` | Yes | Timestamp when the review request was created. |
| `review_answer_timestamp` | `DATETIME2` | Yes | Timestamp when the customer answered the review. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.products`

One product per product ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `product_id` | `NVARCHAR(32)` | No | PK · Product id. |
| `product_category_name` | `NVARCHAR(255)` | Yes | Product category name. |
| `product_category_name_english` | `NVARCHAR(255)` | No | Product category name english. |
| `product_name_length` | `INT` | Yes | Product name length. |
| `product_description_length` | `INT` | Yes | Product description length. |
| `product_photos_qty` | `INT` | Yes | Product photos qty. |
| `product_weight_g` | `INT` | Yes | Product weight g. |
| `product_length_cm` | `INT` | Yes | Product length cm. |
| `product_height_cm` | `INT` | Yes | Product height cm. |
| `product_width_cm` | `INT` | Yes | Product width cm. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.sellers`

One seller per seller ID.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `seller_id` | `NVARCHAR(32)` | No | PK · Seller id. |
| `seller_zip_code_prefix` | `NVARCHAR(5)` | No | Seller zip code prefix. |
| `seller_city` | `NVARCHAR(100)` | No | Seller city. |
| `seller_state` | `NVARCHAR(2)` | No | Seller state. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.category_translation`

One translation per Portuguese category.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `product_category_name` | `NVARCHAR(255)` | No | PK · Product category name. |
| `product_category_name_english` | `NVARCHAR(255)` | No | Product category name english. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### `silver.vw_geolocation_by_zip`

One lookup row per ZIP prefix. The view exposes `zip_code_prefix`, `city`, `state`, `latitude` and `longitude`. The reference DDL ranks city/state pairs by observation count and averages their coordinates within each pair.

## Gold dimensions and facts

### `gold.dim_date`

One calendar day, plus the unknown member. Known keys use YYYYMMDD.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `date_key` | `INT` | No | PK · Integer calendar key in YYYYMMDD format, or -1 for unknown. |
| `full_date` | `DATE` | Yes | Calendar date. The unknown row has a NULL date. |

### `gold.dim_geography`

One geography member per ZIP prefix, plus the unknown member.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `geography_key` | `INT` | No | PK · Warehouse identifier for geography. |
| `zip_code_prefix` | `NVARCHAR(5)` | No | Zip code prefix. |
| `city` | `NVARCHAR(100)` | No | City. |
| `state` | `NVARCHAR(20)` | No | State. |
| `latitude` | `DECIMAL(10,7)` | Yes | Latitude. |
| `longitude` | `DECIMAL(10,7)` | Yes | Longitude. |

### `gold.dim_product`

One member per product, plus the unknown member.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `product_key` | `INT` | No | PK · Warehouse identifier for product. |
| `product_id` | `NVARCHAR(32)` | No | Product id. |
| `product_category_name` | `NVARCHAR(255)` | Yes | Product category name. |
| `product_category_name_english` | `NVARCHAR(255)` | No | Product category name english. |

### `gold.dim_seller`

One member per seller, plus the unknown member.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `seller_key` | `INT` | No | PK · Warehouse identifier for seller. |
| `seller_id` | `NVARCHAR(32)` | No | Seller id. |
| `geography_key` | `INT` | No | FK → `gold.dim_geography` · Warehouse identifier for geography. |

### `gold.dim_order_status`

One member per standardised order status, plus the unknown member.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_status_key` | `INT` | No | PK · Warehouse identifier for order status. |
| `order_status` | `NVARCHAR(50)` | No | Order status. |

### `gold.dim_payment_type`

One member per standardised payment type, plus the unknown member.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `payment_type_key` | `INT` | No | PK · Warehouse identifier for payment type. |
| `payment_type` | `NVARCHAR(50)` | No | Payment type. |

### `gold.dim_customer`

One version per durable customer and effective period, plus the unknown member. Multiple historical rows can share a customer ID in this dimension.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `customer_key` | `INT` | No | PK · Warehouse identifier for customer. |
| `customer_unique_id` | `NVARCHAR(32)` | No | Durable customer identifier across orders. |
| `geography_key` | `INT` | No | FK → `gold.dim_geography` · Warehouse identifier for geography. |
| `valid_from` | `DATETIME2` | No | Start of the customer version's effective period. |
| `valid_to` | `DATETIME2` | Yes | End of the customer version's effective period, if closed. |
| `is_current` | `BIT` | No | Identifies the current customer version. |

### `gold.fact_sales`

One row per order item. Delivery measures describe the order and can repeat across its items.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(32)` | No | PK · Order id. |
| `order_item_id` | `INT` | No | PK · Item sequence within the order. |
| `date_key` | `INT` | No | FK → `gold.dim_date` · Integer calendar key in YYYYMMDD format, or -1 for unknown. |
| `customer_key` | `INT` | No | FK → `gold.dim_customer` · Warehouse identifier for customer. |
| `product_key` | `INT` | No | FK → `gold.dim_product` · Warehouse identifier for product. |
| `seller_key` | `INT` | No | FK → `gold.dim_seller` · Warehouse identifier for seller. |
| `order_status_key` | `INT` | No | FK → `gold.dim_order_status` · Warehouse identifier for order status. |
| `price` | `DECIMAL(10,2)` | No | Item amount in BRL, excluding freight. |
| `freight_value` | `DECIMAL(10,2)` | No | Item freight charge in BRL. |
| `total_item_value` | `DECIMAL(12,2)` | No | Item amount plus freight in BRL. |
| `days_to_deliver` | `INT` | Yes | Elapsed delivery days at order grain. |
| `delivery_delay_days` | `INT` | Yes | Difference in days between actual and estimated delivery. |
| `is_late` | `BIT` | Yes | Late delivery flag at order grain. |

### `gold.fact_payments`

One row per payment line on an order.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `order_id` | `NVARCHAR(32)` | No | PK · Order id. |
| `payment_sequential` | `INT` | No | PK · Payment sequence within the order. |
| `date_key` | `INT` | No | FK → `gold.dim_date` · Integer calendar key in YYYYMMDD format, or -1 for unknown. |
| `customer_key` | `INT` | No | FK → `gold.dim_customer` · Warehouse identifier for customer. |
| `payment_type_key` | `INT` | No | FK → `gold.dim_payment_type` · Warehouse identifier for payment type. |
| `payment_installments` | `INT` | Yes | Number of installments on the payment line. |
| `payment_value` | `DECIMAL(10,2)` | No | Recorded payment line amount in BRL. |

### `gold.fact_reviews`

One row per retained review.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `review_id` | `NVARCHAR(32)` | No | PK · Review id. |
| `order_id` | `NVARCHAR(32)` | No | Order id. |
| `date_key` | `INT` | No | FK → `gold.dim_date` · Integer calendar key in YYYYMMDD format, or -1 for unknown. |
| `customer_key` | `INT` | No | FK → `gold.dim_customer` · Warehouse identifier for customer. |
| `review_score` | `TINYINT` | No | Customer rating on a 1–5 scale. |
| `review_creation_date` | `DATETIME2` | Yes | Timestamp when the review request was created. |
| `review_answer_timestamp` | `DATETIME2` | Yes | Timestamp when the customer answered the review. |

## ETL audit and staging

### `etl.batch_log`

One row per ETL batch. Status is RUNNING, SUCCESS or FAILED.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `batch_id` | `INT` | No | PK · Batch id. |
| `start_ts` | `DATETIME2` | No | Start ts. |
| `end_ts` | `DATETIME2` | Yes | End ts. |
| `status` | `NVARCHAR(20)` | No | Current batch execution status. |

### `etl.load_log`

One row per recorded load event. Counters capture rows read, loaded, rejected or classified as duplicates where the task populates them.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `load_log_id` | `BIGINT` | No | PK · Load log id. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |
| `source_file` | `NVARCHAR(260)` | No | Source file. |
| `destination_table` | `NVARCHAR(260)` | No | Destination table. |
| `loaded_row_count` | `BIGINT` | No | Rows written to the destination for the recorded load. |
| `package_name` | `NVARCHAR(128)` | Yes | Package name. |
| `rows_read` | `BIGINT` | Yes | Rows read by the recorded load. |
| `rows_error` | `BIGINT` | Yes | Rows counted on the error path. |
| `rows_duplicates` | `BIGINT` | Yes | Rows classified as duplicates. |
| `log_ts` | `DATETIME2` | No | Timestamp when the load event was logged. |

### `etl.error_rows`

One row per captured validation or SSIS error. The stage, source key and raw payload support investigation where populated.

| Column | SQL type | Nullable | Meaning or role |
| --- | --- | --- | --- |
| `error_row_id` | `BIGINT` | No | PK · Error row id. |
| `dwh_batch_id` | `INT` | Yes | Batch identifier used to trace the load. |
| `source_table` | `NVARCHAR(128)` | No | Source table. |
| `source_key` | `NVARCHAR(255)` | Yes | Warehouse identifier for source. |
| `error_stage` | `NVARCHAR(128)` | Yes | Validation or processing step that recorded the error. |
| `error_reason` | `NVARCHAR(1000)` | Yes | Reason recorded by the validation or error path. |
| `error_code` | `INT` | Yes | SSIS error code where captured. |
| `error_column` | `INT` | Yes | SSIS error column identifier where captured. |
| `raw_row` | `NVARCHAR(MAX)` | Yes | Original row payload retained for investigation. |
| `dwh_load_ts` | `DATETIME2` | No | Warehouse load timestamp. |

### Fact staging tables

| Stage table | Column definitions and grain |
| --- | --- |
| `etl.stage_fact_sales` | Same projected columns as `gold.fact_sales`, one row per order item. |
| `etl.stage_fact_payments` | Same projected columns as `gold.fact_payments`, one row per payment line. |
| `etl.stage_fact_reviews` | Same projected columns as `gold.fact_reviews`, one row per retained review. |

The staging DDL uses `SELECT TOP (0) ... INTO` to copy the projected fact columns. The publish task checks staged counts against Silver before loading Gold.

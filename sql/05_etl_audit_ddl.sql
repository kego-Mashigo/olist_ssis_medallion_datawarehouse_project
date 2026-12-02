/* Reconstructed from Olist implementation records. Compare column definitions,
   constraints, and indexes with SSMS-generated DDL before deploying. */
USE [olist_dwh];
GO

IF OBJECT_ID(N'etl.batch_log', N'U') IS NULL
BEGIN
    CREATE TABLE etl.batch_log
    (
        batch_id INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        start_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        end_ts DATETIME2 NULL,
        status NVARCHAR(20) NOT NULL DEFAULT N'RUNNING',
        CHECK (status IN (N'RUNNING', N'SUCCESS', N'FAILED'))
    );
END;
GO

IF OBJECT_ID(N'etl.load_log', N'U') IS NULL
BEGIN
    CREATE TABLE etl.load_log
    (
        load_log_id BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        dwh_batch_id INT NULL,
        source_file NVARCHAR(260) NOT NULL,
        destination_table NVARCHAR(260) NOT NULL,
        loaded_row_count BIGINT NOT NULL,
        package_name NVARCHAR(128) NULL,
        rows_read BIGINT NULL,
        rows_error BIGINT NULL,
        rows_duplicates BIGINT NULL,
        log_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'etl.error_rows', N'U') IS NULL
BEGIN
    CREATE TABLE etl.error_rows
    (
        error_row_id BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        dwh_batch_id INT NULL,
        source_table NVARCHAR(128) NOT NULL,
        source_key NVARCHAR(255) NULL,
        error_stage NVARCHAR(128) NULL,
        error_reason NVARCHAR(1000) NULL,
        error_code INT NULL,
        error_column INT NULL,
        raw_row NVARCHAR(MAX) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

-- Fact staging follows the published fact shape. Run 04_gold_ddl.sql first.
IF OBJECT_ID(N'etl.stage_fact_sales', N'U') IS NULL
BEGIN
    SELECT TOP (0)
        order_id, order_item_id, date_key, customer_key, product_key, seller_key, order_status_key, price, freight_value, total_item_value, days_to_deliver, delivery_delay_days, is_late
    INTO etl.stage_fact_sales
    FROM gold.fact_sales;
END;
GO

IF OBJECT_ID(N'etl.stage_fact_payments', N'U') IS NULL
BEGIN
    SELECT TOP (0)
        order_id, payment_sequential, date_key, customer_key, payment_type_key, payment_installments, payment_value
    INTO etl.stage_fact_payments
    FROM gold.fact_payments;
END;
GO

IF OBJECT_ID(N'etl.stage_fact_reviews', N'U') IS NULL
BEGIN
    SELECT TOP (0)
        review_id, order_id, date_key, customer_key, review_score, review_creation_date, review_answer_timestamp
    INTO etl.stage_fact_reviews
    FROM gold.fact_reviews;
END;
GO

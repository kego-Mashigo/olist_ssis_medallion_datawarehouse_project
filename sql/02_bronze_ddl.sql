/* Reconstructed from Olist implementation records. Compare column definitions,
   constraints, and indexes with SSMS-generated DDL before deploying. */
USE [olist_dwh];
GO

IF OBJECT_ID(N'bronze.customers', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.customers
    (
        customer_id NVARCHAR(50) NULL,
        customer_unique_id NVARCHAR(50) NULL,
        customer_zip_code_prefix NVARCHAR(50) NULL,
        customer_city NVARCHAR(255) NULL,
        customer_state NVARCHAR(50) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.geolocation', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.geolocation
    (
        geolocation_zip_code_prefix NVARCHAR(50) NULL,
        geolocation_lat NVARCHAR(100) NULL,
        geolocation_lng NVARCHAR(100) NULL,
        geolocation_city NVARCHAR(255) NULL,
        geolocation_state NVARCHAR(50) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.order_items', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.order_items
    (
        order_id NVARCHAR(50) NULL,
        order_item_id NVARCHAR(50) NULL,
        product_id NVARCHAR(50) NULL,
        seller_id NVARCHAR(50) NULL,
        shipping_limit_date NVARCHAR(100) NULL,
        price NVARCHAR(100) NULL,
        freight_value NVARCHAR(100) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.order_payments', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.order_payments
    (
        order_id NVARCHAR(50) NULL,
        payment_sequential NVARCHAR(50) NULL,
        payment_type NVARCHAR(100) NULL,
        payment_installments NVARCHAR(50) NULL,
        payment_value NVARCHAR(100) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.order_reviews', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.order_reviews
    (
        review_id NVARCHAR(50) NULL,
        order_id NVARCHAR(50) NULL,
        review_score NVARCHAR(50) NULL,
        review_comment_title NVARCHAR(MAX) NULL,
        review_comment_message NVARCHAR(MAX) NULL,
        review_creation_date NVARCHAR(100) NULL,
        review_answer_timestamp NVARCHAR(100) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.orders', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.orders
    (
        order_id NVARCHAR(50) NULL,
        customer_id NVARCHAR(50) NULL,
        order_status NVARCHAR(100) NULL,
        order_purchase_timestamp NVARCHAR(100) NULL,
        order_approved_at NVARCHAR(100) NULL,
        order_delivered_carrier_date NVARCHAR(100) NULL,
        order_delivered_customer_date NVARCHAR(100) NULL,
        order_estimated_delivery_date NVARCHAR(100) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.products', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.products
    (
        product_id NVARCHAR(50) NULL,
        product_category_name NVARCHAR(255) NULL,
        product_name_lenght NVARCHAR(50) NULL,
        product_description_lenght NVARCHAR(50) NULL,
        product_photos_qty NVARCHAR(50) NULL,
        product_weight_g NVARCHAR(50) NULL,
        product_length_cm NVARCHAR(50) NULL,
        product_height_cm NVARCHAR(50) NULL,
        product_width_cm NVARCHAR(50) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.sellers', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.sellers
    (
        seller_id NVARCHAR(50) NULL,
        seller_zip_code_prefix NVARCHAR(50) NULL,
        seller_city NVARCHAR(100) NULL,
        seller_state NVARCHAR(50) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO

IF OBJECT_ID(N'bronze.product_category_name_translation', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.product_category_name_translation
    (
        product_category_name NVARCHAR(255) NULL,
        product_category_name_english NVARCHAR(255) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        dwh_source_file NVARCHAR(260) NULL,
        dwh_batch_id INT NULL
    );
END;
GO


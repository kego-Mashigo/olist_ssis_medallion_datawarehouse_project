/* Reconstructed from Olist implementation records. Compare column definitions,
   constraints, and indexes with SSMS-generated DDL before deploying. */
USE [olist_dwh];
GO

IF OBJECT_ID(N'silver.customers', N'U') IS NULL
BEGIN
    CREATE TABLE silver.customers
    (
        customer_id NVARCHAR(32) NOT NULL PRIMARY KEY,
        customer_unique_id NVARCHAR(32) NOT NULL,
        customer_zip_code_prefix NVARCHAR(5) NOT NULL,
        customer_city NVARCHAR(100) NOT NULL,
        customer_state NVARCHAR(2) NOT NULL,
        raw_row NVARCHAR(MAX) NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.geolocation', N'U') IS NULL
BEGIN
    CREATE TABLE silver.geolocation
    (
        zip_code_prefix NVARCHAR(5) NOT NULL,
        latitude DECIMAL(10,7) NOT NULL,
        longitude DECIMAL(10,7) NOT NULL,
        city NVARCHAR(100) NOT NULL,
        [state] NVARCHAR(2) NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.orders', N'U') IS NULL
BEGIN
    CREATE TABLE silver.orders
    (
        order_id NVARCHAR(32) NOT NULL PRIMARY KEY,
        customer_id NVARCHAR(32) NOT NULL,
        order_status NVARCHAR(50) NOT NULL,
        order_purchase_timestamp DATETIME2 NOT NULL,
        order_approved_at DATETIME2 NULL,
        order_delivered_carrier_date DATETIME2 NULL,
        order_delivered_customer_date DATETIME2 NULL,
        order_estimated_delivery_date DATETIME2 NULL,
        is_delivered BIT NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.order_items', N'U') IS NULL
BEGIN
    CREATE TABLE silver.order_items
    (
        order_id NVARCHAR(32) NOT NULL,
        order_item_id INT NOT NULL,
        product_id NVARCHAR(32) NOT NULL,
        seller_id NVARCHAR(32) NOT NULL,
        shipping_limit_date DATETIME2 NULL,
        price DECIMAL(10,2) NOT NULL,
        freight_value DECIMAL(10,2) NOT NULL,
        total_item_value DECIMAL(12,2) NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        PRIMARY KEY (order_id, order_item_id)
    );
END;
GO

IF OBJECT_ID(N'silver.order_payments', N'U') IS NULL
BEGIN
    CREATE TABLE silver.order_payments
    (
        order_id NVARCHAR(32) NOT NULL,
        payment_sequential INT NOT NULL,
        payment_type NVARCHAR(50) NOT NULL,
        payment_installments INT NULL,
        payment_value DECIMAL(10,2) NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
        PRIMARY KEY (order_id, payment_sequential)
    );
END;
GO

IF OBJECT_ID(N'silver.order_reviews', N'U') IS NULL
BEGIN
    CREATE TABLE silver.order_reviews
    (
        review_id NVARCHAR(32) NOT NULL PRIMARY KEY,
        order_id NVARCHAR(32) NOT NULL,
        review_score TINYINT NOT NULL,
        review_comment_title NVARCHAR(MAX) NULL,
        review_comment_message NVARCHAR(MAX) NULL,
        review_creation_date DATETIME2 NULL,
        review_answer_timestamp DATETIME2 NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.products', N'U') IS NULL
BEGIN
    CREATE TABLE silver.products
    (
        product_id NVARCHAR(32) NOT NULL PRIMARY KEY,
        product_category_name NVARCHAR(255) NULL,
        product_category_name_english NVARCHAR(255) NOT NULL,
        product_name_length INT NULL,
        product_description_length INT NULL,
        product_photos_qty INT NULL,
        product_weight_g INT NULL,
        product_length_cm INT NULL,
        product_height_cm INT NULL,
        product_width_cm INT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.sellers', N'U') IS NULL
BEGIN
    CREATE TABLE silver.sellers
    (
        seller_id NVARCHAR(32) NOT NULL PRIMARY KEY,
        seller_zip_code_prefix NVARCHAR(5) NOT NULL,
        seller_city NVARCHAR(100) NOT NULL,
        seller_state NVARCHAR(2) NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

IF OBJECT_ID(N'silver.category_translation', N'U') IS NULL
BEGIN
    CREATE TABLE silver.category_translation
    (
        product_category_name NVARCHAR(255) NOT NULL PRIMARY KEY,
        product_category_name_english NVARCHAR(255) NOT NULL,
        dwh_load_ts DATETIME2 NOT NULL DEFAULT SYSDATETIME()
    );
END;
GO

-- Reconstructed one-row-per-ZIP lookup. Select the most frequent city/state pair.
IF OBJECT_ID(N'silver.vw_geolocation_by_zip', N'V') IS NULL
EXEC(N'CREATE VIEW silver.vw_geolocation_by_zip AS
WITH Locations AS
(
    SELECT zip_code_prefix, city, [state], COUNT_BIG(*) AS observations,
           AVG(latitude) AS latitude, AVG(longitude) AS longitude
    FROM silver.geolocation
    GROUP BY zip_code_prefix, city, [state]
),
Ranked AS
(
    SELECT *, ROW_NUMBER() OVER
        (PARTITION BY zip_code_prefix ORDER BY observations DESC, [state], city) AS zip_rank
    FROM Locations
)
SELECT zip_code_prefix, city, [state], latitude, longitude
FROM Ranked
WHERE zip_rank = 1;');
GO

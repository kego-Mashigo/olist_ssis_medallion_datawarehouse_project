/* Reconstructed from Olist implementation records. Compare column definitions,
   constraints, and indexes with SSMS-generated DDL before deploying. */
-- Run the existing SSIS dimension load and unknown-member seed before loading facts.
USE [olist_dwh];
GO

IF OBJECT_ID(N'gold.dim_date', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_date
    (
        date_key INT NOT NULL,
        full_date DATE NULL,
        CONSTRAINT PK_gold_dim_date PRIMARY KEY (date_key),
        CONSTRAINT UQ_gold_dim_date_full_date UNIQUE (full_date),
        CONSTRAINT CK_gold_dim_date_key CHECK
        (
            (date_key = -1 AND full_date IS NULL)
            OR (full_date IS NOT NULL
                AND date_key = CONVERT(INT, CONVERT(CHAR(8), full_date, 112)))
        )
    );
END;
GO

IF OBJECT_ID(N'gold.dim_geography', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_geography
    (
        geography_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        zip_code_prefix NVARCHAR(5) NOT NULL UNIQUE,
        city NVARCHAR(100) NOT NULL,
        [state] NVARCHAR(20) NOT NULL,
        latitude DECIMAL(10,7) NULL,
        longitude DECIMAL(10,7) NULL
    );
END;
GO

IF OBJECT_ID(N'gold.dim_product', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_product
    (
        product_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        product_id NVARCHAR(32) NOT NULL UNIQUE,
        product_category_name NVARCHAR(255) NULL,
        product_category_name_english NVARCHAR(255) NOT NULL
    );
END;
GO

IF OBJECT_ID(N'gold.dim_seller', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_seller
    (
        seller_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        seller_id NVARCHAR(32) NOT NULL UNIQUE,
        geography_key INT NOT NULL REFERENCES gold.dim_geography (geography_key)
    );
END;
GO

IF OBJECT_ID(N'gold.dim_order_status', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_order_status
    (
        order_status_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        order_status NVARCHAR(50) NOT NULL UNIQUE
    );
END;
GO

IF OBJECT_ID(N'gold.dim_payment_type', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_payment_type
    (
        payment_type_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        payment_type NVARCHAR(50) NOT NULL UNIQUE
    );
END;
GO

IF OBJECT_ID(N'gold.dim_customer', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_customer
    (
        customer_key INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        customer_unique_id NVARCHAR(32) NOT NULL,
        geography_key INT NOT NULL REFERENCES gold.dim_geography (geography_key),
        valid_from DATETIME2 NOT NULL,
        valid_to DATETIME2 NULL,
        is_current BIT NOT NULL
    );
END;
GO

IF OBJECT_ID(N'gold.fact_sales', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_sales
    (
        order_id NVARCHAR(32) NOT NULL,
        order_item_id INT NOT NULL,
        date_key INT NOT NULL REFERENCES gold.dim_date (date_key),
        customer_key INT NOT NULL REFERENCES gold.dim_customer (customer_key),
        product_key INT NOT NULL REFERENCES gold.dim_product (product_key),
        seller_key INT NOT NULL REFERENCES gold.dim_seller (seller_key),
        order_status_key INT NOT NULL REFERENCES gold.dim_order_status (order_status_key),
        price DECIMAL(10,2) NOT NULL,
        freight_value DECIMAL(10,2) NOT NULL,
        total_item_value DECIMAL(12,2) NOT NULL,
        days_to_deliver INT NULL,
        delivery_delay_days INT NULL,
        is_late BIT NULL,
        PRIMARY KEY (order_id, order_item_id)
    );
END;
GO

IF OBJECT_ID(N'gold.fact_payments', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_payments
    (
        order_id NVARCHAR(32) NOT NULL,
        payment_sequential INT NOT NULL,
        date_key INT NOT NULL REFERENCES gold.dim_date (date_key),
        customer_key INT NOT NULL REFERENCES gold.dim_customer (customer_key),
        payment_type_key INT NOT NULL REFERENCES gold.dim_payment_type (payment_type_key),
        payment_installments INT NULL,
        payment_value DECIMAL(10,2) NOT NULL,
        PRIMARY KEY (order_id, payment_sequential)
    );
END;
GO

IF OBJECT_ID(N'gold.fact_reviews', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_reviews
    (
        review_id NVARCHAR(32) NOT NULL,
        order_id NVARCHAR(32) NOT NULL,
        date_key INT NOT NULL REFERENCES gold.dim_date (date_key),
        customer_key INT NOT NULL REFERENCES gold.dim_customer (customer_key),
        review_score TINYINT NOT NULL,
        review_creation_date DATETIME2 NULL,
        review_answer_timestamp DATETIME2 NULL,
        PRIMARY KEY (review_id)
    );
END;
GO


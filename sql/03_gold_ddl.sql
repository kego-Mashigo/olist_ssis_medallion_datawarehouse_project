USE [olist_dwh];
GO

IF SCHEMA_ID(N'gold') IS NULL
    EXEC(N'CREATE SCHEMA gold AUTHORIZATION dbo;');
GO

/* 1. Calendar date */
IF OBJECT_ID(N'gold.dim_date', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_date
    (
        date_key  INT  NOT NULL,
        full_date DATE NULL,

        CONSTRAINT PK_gold_dim_date PRIMARY KEY (date_key),
        CONSTRAINT UQ_gold_dim_date_full_date UNIQUE (full_date),
        CONSTRAINT CK_gold_dim_date_key CHECK
        (
            (date_key = -1 AND full_date IS NULL)
            OR
            (
                full_date IS NOT NULL
                AND date_key = CONVERT(INT, CONVERT(CHAR(8), full_date, 112))
            )
        )
    );
END;
GO

/* 2. Geography — one row per ZIP prefix */
IF OBJECT_ID(N'gold.dim_geography', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_geography
    (
        geography_key INT IDENTITY(1,1) NOT NULL,
        zip_prefix    CHAR(5)          NOT NULL,
        city          NVARCHAR(100)   NULL,
        state_code    CHAR(2)          NULL,
        latitude      DECIMAL(9,6)     NULL,
        longitude     DECIMAL(9,6)     NULL,

        CONSTRAINT PK_gold_dim_geography PRIMARY KEY (geography_key),
        CONSTRAINT UQ_gold_dim_geography_zip UNIQUE (zip_prefix)
    );
END;
GO

/* 3. Product — one row per product ID */
IF OBJECT_ID(N'gold.dim_product', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_product
    (
        product_key       INT IDENTITY(1,1) NOT NULL,
        product_id        VARCHAR(32)      NOT NULL,
        category_name_pt  NVARCHAR(100)   NULL,
        category_name_en  NVARCHAR(100)   NOT NULL,
        product_weight_g  INT             NULL,
        product_length_cm INT             NULL,
        product_height_cm INT             NULL,
        product_width_cm  INT             NULL,

        CONSTRAINT PK_gold_dim_product PRIMARY KEY (product_key),
        CONSTRAINT UQ_gold_dim_product_id UNIQUE (product_id)
    );
END;
GO

/* 4. Seller — one row per seller ID */
IF OBJECT_ID(N'gold.dim_seller', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_seller
    (
        seller_key    INT IDENTITY(1,1) NOT NULL,
        seller_id     VARCHAR(32)      NOT NULL,
        geography_key INT              NOT NULL,
        seller_city   NVARCHAR(100)   NULL,
        seller_state  CHAR(2)          NULL,

        CONSTRAINT PK_gold_dim_seller PRIMARY KEY (seller_key),
        CONSTRAINT UQ_gold_dim_seller_id UNIQUE (seller_id),
        CONSTRAINT FK_gold_dim_seller_geography FOREIGN KEY (geography_key)
            REFERENCES gold.dim_geography (geography_key)
    );
END;
GO

/* 5. Order status */
IF OBJECT_ID(N'gold.dim_order_status', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_order_status
    (
        order_status_key INT IDENTITY(1,1) NOT NULL,
        order_status     NVARCHAR(30)     NOT NULL,

        CONSTRAINT PK_gold_dim_order_status PRIMARY KEY (order_status_key),
        CONSTRAINT UQ_gold_dim_order_status UNIQUE (order_status)
    );
END;
GO

/* 6. Payment type */
IF OBJECT_ID(N'gold.dim_payment_type', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_payment_type
    (
        payment_type_key INT IDENTITY(1,1) NOT NULL,
        payment_type     NVARCHAR(30)     NOT NULL,

        CONSTRAINT PK_gold_dim_payment_type PRIMARY KEY (payment_type_key),
        CONSTRAINT UQ_gold_dim_payment_type UNIQUE (payment_type)
    );
END;
GO

/* 7. Customer — one row per customer and version start */
IF OBJECT_ID(N'gold.dim_customer', N'U') IS NULL
BEGIN
    CREATE TABLE gold.dim_customer
    (
        customer_key       INT IDENTITY(1,1) NOT NULL,
        customer_unique_id VARCHAR(32)      NOT NULL,
        geography_key      INT              NOT NULL,
        customer_city      NVARCHAR(100)   NULL,
        customer_state     CHAR(2)          NULL,
        valid_from         DATETIME2(7)     NULL,
        valid_to           DATETIME2(7)     NULL,
        is_current         BIT              NOT NULL,

        CONSTRAINT PK_gold_dim_customer PRIMARY KEY (customer_key),
        CONSTRAINT UQ_gold_dim_customer_version
            UNIQUE (customer_unique_id, valid_from),
        CONSTRAINT FK_gold_dim_customer_geography FOREIGN KEY (geography_key)
            REFERENCES gold.dim_geography (geography_key),
        CONSTRAINT CK_gold_dim_customer_validity CHECK
        (
            (
                customer_key = -1
                AND valid_from IS NULL
                AND valid_to IS NULL
                AND is_current = 1
            )
            OR
            (
                customer_key <> -1
                AND valid_from IS NOT NULL
                AND
                (
                    (is_current = 1 AND valid_to IS NULL)
                    OR
                    (is_current = 0 AND valid_to IS NOT NULL AND valid_to > valid_from)
                )
            )
        )
    );

    CREATE UNIQUE INDEX UX_gold_dim_customer_current
        ON gold.dim_customer (customer_unique_id)
        WHERE is_current = 1;
END;
GO

/* 8. Sales — one row per order item */
IF OBJECT_ID(N'gold.fact_sales', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_sales
    (
        order_id             VARCHAR(32)   NOT NULL,
        order_item_id        INT           NOT NULL,
        date_key             INT           NOT NULL,
        customer_key         INT           NOT NULL,
        product_key          INT           NOT NULL,
        seller_key           INT           NOT NULL,
        order_status_key     INT           NOT NULL,
        price                DECIMAL(10,2) NOT NULL,
        freight_value        DECIMAL(10,2) NOT NULL,
        total_item_value     DECIMAL(11,2) NOT NULL,
        days_to_deliver      INT           NULL,
        delivery_delay_days  INT           NULL,
        is_late              BIT           NULL,

        CONSTRAINT PK_gold_fact_sales PRIMARY KEY (order_id, order_item_id),
        CONSTRAINT FK_gold_fact_sales_date FOREIGN KEY (date_key)
            REFERENCES gold.dim_date (date_key),
        CONSTRAINT FK_gold_fact_sales_customer FOREIGN KEY (customer_key)
            REFERENCES gold.dim_customer (customer_key),
        CONSTRAINT FK_gold_fact_sales_product FOREIGN KEY (product_key)
            REFERENCES gold.dim_product (product_key),
        CONSTRAINT FK_gold_fact_sales_seller FOREIGN KEY (seller_key)
            REFERENCES gold.dim_seller (seller_key),
        CONSTRAINT FK_gold_fact_sales_status FOREIGN KEY (order_status_key)
            REFERENCES gold.dim_order_status (order_status_key)
    );
END;
GO

/* 9. Payments — one row per payment line */
IF OBJECT_ID(N'gold.fact_payments', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_payments
    (
        order_id             VARCHAR(32)   NOT NULL,
        payment_sequential   INT           NOT NULL,
        date_key             INT           NOT NULL,
        customer_key         INT           NOT NULL,
        payment_type_key     INT           NOT NULL,
        payment_installments INT           NULL,
        payment_value        DECIMAL(10,2) NOT NULL,

        CONSTRAINT PK_gold_fact_payments
            PRIMARY KEY (order_id, payment_sequential),
        CONSTRAINT FK_gold_fact_payments_date FOREIGN KEY (date_key)
            REFERENCES gold.dim_date (date_key),
        CONSTRAINT FK_gold_fact_payments_customer FOREIGN KEY (customer_key)
            REFERENCES gold.dim_customer (customer_key),
        CONSTRAINT FK_gold_fact_payments_type FOREIGN KEY (payment_type_key)
            REFERENCES gold.dim_payment_type (payment_type_key)
    );
END;
GO

/* 10. Reviews — one row per review after Silver deduplication */
IF OBJECT_ID(N'gold.fact_reviews', N'U') IS NULL
BEGIN
    CREATE TABLE gold.fact_reviews
    (
        review_id               VARCHAR(32)  NOT NULL,
        order_id                VARCHAR(32)  NOT NULL,
        date_key                INT          NOT NULL,
        customer_key            INT          NOT NULL,
        review_score            TINYINT      NOT NULL,
        review_creation_date    DATE         NULL,
        review_answer_timestamp DATETIME2(7) NULL,

        CONSTRAINT PK_gold_fact_reviews PRIMARY KEY (review_id),
        CONSTRAINT CK_gold_fact_reviews_score CHECK (review_score BETWEEN 1 AND 5),
        CONSTRAINT FK_gold_fact_reviews_date FOREIGN KEY (date_key)
            REFERENCES gold.dim_date (date_key),
        CONSTRAINT FK_gold_fact_reviews_customer FOREIGN KEY (customer_key)
            REFERENCES gold.dim_customer (customer_key)
    );
END;
GO
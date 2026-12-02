/*
Olist Phase 5. Run in olist_dwh after a completed full refresh.
One result set. Zero rows means all checks passed.
For SSIS, change @FailOnViolation to 1 and use ResultSet = None.
For a post-publish audit use ALL. For separate gates use BRONZE,
SILVER, DIMENSIONS or FACTS in the relevant task.

Confirm the business-key and fact-key mappings below against your DDL.
The Bronze baseline is the previously verified CSV record count,
excluding headers and respecting quoted multiline review comments.
Update it when the source extract changes.
*/

USE [olist_dwh];
GO

SET NOCOUNT ON;

DECLARE @Scope varchar(12) = 'ALL';
DECLARE @FailOnViolation bit = 0;

IF @Scope IS NULL OR @Scope NOT IN ('ALL', 'BRONZE', 'SILVER', 'DIMENSIONS', 'FACTS')
    THROW 51000, 'Invalid Olist quality-check scope.', 1;

    DROP TABLE IF EXISTS #Violations;
CREATE TABLE #Violations
(
    check_id tinyint NOT NULL,
    object_name nvarchar(257) NOT NULL,
    detail nvarchar(1000) NOT NULL
);

IF @Scope IN ('ALL', 'BRONZE')
BEGIN
    DECLARE @BronzeCounts TABLE
    (
        object_name nvarchar(257),
        expected_rows bigint,
        actual_rows bigint
    );

    INSERT @BronzeCounts
    SELECT N'bronze.customers', 99441, COUNT_BIG(*) FROM bronze.customers
    UNION ALL SELECT N'bronze.geolocation', 1000163, COUNT_BIG(*) FROM bronze.geolocation
    UNION ALL SELECT N'bronze.order_items', 112650, COUNT_BIG(*) FROM bronze.order_items
    UNION ALL SELECT N'bronze.order_payments', 103886, COUNT_BIG(*) FROM bronze.order_payments
    UNION ALL SELECT N'bronze.order_reviews', 99224, COUNT_BIG(*) FROM bronze.order_reviews
    UNION ALL SELECT N'bronze.orders', 99441, COUNT_BIG(*) FROM bronze.orders
    UNION ALL SELECT N'bronze.products', 32951, COUNT_BIG(*) FROM bronze.products
    UNION ALL SELECT N'bronze.sellers', 3095, COUNT_BIG(*) FROM bronze.sellers
    UNION ALL SELECT N'bronze.product_category_name_translation', 71, COUNT_BIG(*)
    FROM bronze.product_category_name_translation;

    INSERT #Violations
    SELECT 1, object_name, CONCAT(N'Expected ', expected_rows, N' rows, found ', actual_rows)
    FROM @BronzeCounts
    WHERE expected_rows <> actual_rows;
END;

IF @Scope IN ('ALL', 'SILVER')
BEGIN
    INSERT #Violations
    SELECT 2, N'silver.order_reviews',
           CONCAT(N'review_id=', review_id, N', rows=', COUNT_BIG(*))
    FROM silver.order_reviews
    GROUP BY review_id
    HAVING COUNT_BIG(*) > 1;

   INSERT #Violations
SELECT 3, N'silver.vw_geolocation_by_zip',
       CONCAT(
           N'ZIP prefix=',
           COALESCE(CONVERT(nvarchar(30), g.zip_prefix), N'<NULL>'),
           N', rows=', COUNT_BIG(*)
       )
FROM silver.vw_geolocation_by_zip AS g
GROUP BY g.zip_prefix
HAVING COUNT_BIG(*) > 1 OR g.zip_prefix IS NULL;

    INSERT #Violations
    SELECT 10, N'silver.order_items',
           CONCAT(N'order_id=', order_id, N', item=', order_item_id,
                  N', price=', price, N', freight=', freight_value)
    FROM silver.order_items
    WHERE price < 0 OR freight_value < 0;
END;

IF @Scope IN ('ALL', 'DIMENSIONS')
BEGIN
    -- Adjust the mapped names if your dimension DDL uses different names.
    DECLARE @Dimensions TABLE (table_name sysname, surrogate_key sysname, business_key sysname);
    INSERT @Dimensions VALUES
        ('dim_date', 'date_key', 'full_date'),
        ('dim_customer', 'customer_key', 'customer_unique_id'),
        ('dim_product', 'product_key', 'product_id'),
        ('dim_seller', 'seller_key', 'seller_id'),
        ('dim_order_status', 'order_status_key', 'order_status'),
        ('dim_payment_type', 'payment_type_key', 'payment_type');

    IF OBJECT_ID(N'gold.dim_geography', N'U') IS NOT NULL
        INSERT @Dimensions VALUES ('dim_geography', 'geography_key', 'zip_prefix');

    INSERT #Violations
    SELECT 4, CONCAT(N'gold.', t.name), N'Dimension requires a key mapping.'
    FROM sys.tables AS t
    WHERE t.schema_id = SCHEMA_ID(N'gold') AND t.name LIKE N'dim[_]%'
      AND NOT EXISTS (SELECT 1 FROM @Dimensions AS d WHERE d.table_name = t.name);

    DECLARE @Table sysname, @SK sysname, @BK sysname;
    DECLARE @Object nvarchar(257), @SQL nvarchar(max);
    DECLARE dimension_cursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT table_name, surrogate_key, business_key FROM @Dimensions;

    OPEN dimension_cursor;
    FETCH NEXT FROM dimension_cursor INTO @Table, @SK, @BK;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Object = N'gold.' + QUOTENAME(@Table);

        IF COL_LENGTH(@Object, @SK) IS NULL OR COL_LENGTH(@Object, @BK) IS NULL
            INSERT #Violations VALUES (4, @Object, CONCAT(N'Check dimension mapping: ', @SK, N', ', @BK));
        ELSE
        BEGIN
            SET @SQL = N'
                INSERT #Violations
                SELECT 4, @Object, CONCAT(N''NULL business key for surrogate key '', ' + QUOTENAME(@SK) + N')
                FROM ' + @Object + N'
                WHERE ' + QUOTENAME(@BK) + N' IS NULL AND ' + QUOTENAME(@SK) + N' <> -1;

                INSERT #Violations
                SELECT 5, @Object, CONCAT(N''Surrogate key='', COALESCE(CONVERT(nvarchar(50), '
                    + QUOTENAME(@SK) + N'), N''<NULL>''), N'', rows='', COUNT_BIG(*))
                FROM ' + @Object + N'
                GROUP BY ' + QUOTENAME(@SK) + N'
                HAVING COUNT_BIG(*) > 1 OR ' + QUOTENAME(@SK) + N' IS NULL;';
            EXEC sys.sp_executesql @SQL, N'@Object nvarchar(257)', @Object = @Object;
        END;

        FETCH NEXT FROM dimension_cursor INTO @Table, @SK, @BK;
    END;
    CLOSE dimension_cursor;
    DEALLOCATE dimension_cursor;

    INSERT #Violations
    SELECT 9, N'gold.dim_customer',
           CONCAT(N'customer_unique_id=', customer_unique_id, N', current rows=',
                  SUM(CONVERT(bigint, CASE WHEN is_current = 1 THEN 1 ELSE 0 END)))
    FROM gold.dim_customer
    WHERE customer_key <> -1
    GROUP BY customer_unique_id
    HAVING SUM(CONVERT(bigint, CASE WHEN is_current = 1 THEN 1 ELSE 0 END)) <> 1;
END;

IF @Scope IN ('ALL', 'FACTS')
BEGIN
    -- Add any other fact-to-dimension mappings used in your Gold DDL.
    DECLARE @FactKeys TABLE (fact_table sysname, fact_key sysname, dim_table sysname, dim_key sysname);
    INSERT @FactKeys VALUES
        ('fact_sales', 'date_key', 'dim_date', 'date_key'),
        ('fact_sales', 'customer_key', 'dim_customer', 'customer_key'),
        ('fact_sales', 'product_key', 'dim_product', 'product_key'),
        ('fact_sales', 'seller_key', 'dim_seller', 'seller_key'),
        ('fact_sales', 'order_status_key', 'dim_order_status', 'order_status_key'),
        ('fact_payments', 'date_key', 'dim_date', 'date_key'),
        ('fact_payments', 'customer_key', 'dim_customer', 'customer_key'),
        ('fact_payments', 'payment_type_key', 'dim_payment_type', 'payment_type_key'),
        ('fact_reviews', 'date_key', 'dim_date', 'date_key'),
        ('fact_reviews', 'customer_key', 'dim_customer', 'customer_key');

    -- Include single-column foreign keys declared in the database, if any.
    INSERT @FactKeys
    SELECT DISTINCT f.name, fc.name, d.name, dc.name
    FROM sys.foreign_key_columns AS fk
    JOIN sys.tables AS f ON f.object_id = fk.parent_object_id
    JOIN sys.tables AS d ON d.object_id = fk.referenced_object_id
    JOIN sys.columns AS fc ON fc.object_id = f.object_id AND fc.column_id = fk.parent_column_id
    JOIN sys.columns AS dc ON dc.object_id = d.object_id AND dc.column_id = fk.referenced_column_id
    WHERE f.schema_id = SCHEMA_ID(N'gold') AND d.schema_id = SCHEMA_ID(N'gold')
      AND f.name LIKE N'fact[_]%' AND d.name LIKE N'dim[_]%'
      AND 1 = (SELECT COUNT(*) FROM sys.foreign_key_columns AS parts
               WHERE parts.constraint_object_id = fk.constraint_object_id)
      AND NOT EXISTS
          (SELECT 1 FROM @FactKeys AS k WHERE k.fact_table = f.name AND k.fact_key = fc.name);

    DECLARE @Fact sysname, @FK sysname, @Dim sysname, @DK sysname;
    DECLARE @FactObject nvarchar(257), @DimObject nvarchar(257), @FKSQL nvarchar(max);
    DECLARE fact_cursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT fact_table, fact_key, dim_table, dim_key FROM @FactKeys;

    OPEN fact_cursor;
    FETCH NEXT FROM fact_cursor INTO @Fact, @FK, @Dim, @DK;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @FactObject = N'gold.' + QUOTENAME(@Fact);
        SET @DimObject = N'gold.' + QUOTENAME(@Dim);

        IF COL_LENGTH(@FactObject, @FK) IS NULL OR COL_LENGTH(@DimObject, @DK) IS NULL
            INSERT #Violations VALUES
                (6, @FactObject, CONCAT(N'Check FK mapping: ', @FK, N' → ', @DimObject, N'.', @DK));
        ELSE
        BEGIN
            SET @FKSQL = N'
                INSERT #Violations
                SELECT 6, @FactObject,
                       CONCAT(@FK, N''='', COALESCE(CONVERT(nvarchar(50), f.' + QUOTENAME(@FK)
                       + N'), N''<NULL>''), N'', affected rows='', COUNT_BIG(*))
                FROM ' + @FactObject + N' AS f
                WHERE NOT EXISTS
                    (SELECT 1 FROM ' + @DimObject + N' AS d
                     WHERE d.' + QUOTENAME(@DK) + N' = f.' + QUOTENAME(@FK) + N')
                GROUP BY f.' + QUOTENAME(@FK) + N';';
            EXEC sys.sp_executesql @FKSQL, N'@FactObject nvarchar(257), @FK sysname',
                @FactObject = @FactObject, @FK = @FK;
        END;

        FETCH NEXT FROM fact_cursor INTO @Fact, @FK, @Dim, @DK;
    END;
    CLOSE fact_cursor;
    DEALLOCATE fact_cursor;

    DECLARE @SilverSales decimal(38, 4), @GoldSales decimal(38, 4);
    DECLARE @SilverPayments decimal(38, 4), @GoldPayments decimal(38, 4);

    SELECT @SilverSales = SUM(CONVERT(decimal(38, 4), price)) FROM silver.order_items;
    SELECT @GoldSales = SUM(CONVERT(decimal(38, 4), price)) FROM gold.fact_sales;
    SELECT @SilverPayments = SUM(CONVERT(decimal(38, 4), payment_value)) FROM silver.order_payments;
    SELECT @GoldPayments = SUM(CONVERT(decimal(38, 4), payment_value)) FROM gold.fact_payments;

    IF @SilverSales <> @GoldSales OR (@SilverSales IS NULL AND @GoldSales IS NOT NULL)
       OR (@SilverSales IS NOT NULL AND @GoldSales IS NULL)
        INSERT #Violations VALUES (7, N'gold.fact_sales',
            CONCAT(N'Silver price total=', COALESCE(CONVERT(nvarchar(50), @SilverSales), N'<NULL>'),
                   N', Gold price total=', COALESCE(CONVERT(nvarchar(50), @GoldSales), N'<NULL>')));

    IF @SilverPayments <> @GoldPayments OR (@SilverPayments IS NULL AND @GoldPayments IS NOT NULL)
       OR (@SilverPayments IS NOT NULL AND @GoldPayments IS NULL)
        INSERT #Violations VALUES (8, N'gold.fact_payments',
            CONCAT(N'Silver payment total=', COALESCE(CONVERT(nvarchar(50), @SilverPayments), N'<NULL>'),
                   N', Gold payment total=', COALESCE(CONVERT(nvarchar(50), @GoldPayments), N'<NULL>')));
END;

IF @FailOnViolation = 1 AND EXISTS (SELECT 1 FROM #Violations)
BEGIN
    DECLARE @Message nvarchar(2048);
    SELECT TOP (1) @Message = CONCAT(N'Olist quality check ', check_id, N' failed on ',
                                     object_name, N'. ', detail)
    FROM #Violations
    ORDER BY check_id, object_name, detail;

    DROP TABLE #Violations;
    THROW 51001, @Message, 1;
END;

IF @FailOnViolation = 0
    SELECT check_id, object_name, detail FROM #Violations ORDER BY check_id, object_name, detail;

DROP TABLE #Violations;

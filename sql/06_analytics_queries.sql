/*
Olist Phase 6. Run after a successful Gold refresh in SSMS.
Each numbered query runs independently in olist_dwh.
Sales revenue is item price before freight. Q6 uses recorded payment amounts.
Q1 and Q7 count orders represented in Gold sales.
Delivery reporting uses the published is_late and days_to_deliver values.
Q4 and Q8 require a populated, consistent late flag for each eligible order.
Q5 requires populated, consistent and nonnegative delivery days per order.
Validate that delivered orders with a missing promised date have a NULL
is_late flag in your Gold load before interpreting the on-time results.

If a column is missing, run this schema check separately and compare:
SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'gold'
ORDER BY TABLE_NAME, ORDINAL_POSITION;
*/
USE [olist_dwh];
GO
SET NOCOUNT ON;
GO

-- Q1. Monthly item revenue and distinct orders by purchase month, 2017–2018.
;WITH Months AS
(
    SELECT DISTINCT DATEFROMPARTS(YEAR(full_date), MONTH(full_date), 1) AS month_start
    FROM gold.dim_date
    WHERE full_date >= '20170101' AND full_date < '20190101'
),
MonthlySales AS
(
    SELECT DATEFROMPARTS(YEAR(d.full_date), MONTH(d.full_date), 1) AS month_start,
           SUM(s.price) AS revenue_brl,
           COUNT_BIG(DISTINCT s.order_id) AS order_count
    FROM gold.fact_sales AS s
    JOIN gold.dim_date AS d ON d.date_key = s.date_key
    WHERE d.full_date >= '20170101' AND d.full_date < '20190101'
    GROUP BY DATEFROMPARTS(YEAR(d.full_date), MONTH(d.full_date), 1)
)
SELECT m.month_start, COALESCE(s.revenue_brl, 0) AS revenue_brl,
       COALESCE(s.order_count, 0) AS order_count
FROM Months AS m
LEFT JOIN MonthlySales AS s ON s.month_start = m.month_start
ORDER BY m.month_start;
GO

-- Q2. Top ten known English product categories by item revenue.
;WITH CategorySales AS
(
    SELECT NULLIF(LTRIM(RTRIM(p.category_name_en)), '') AS category_english,
           s.price
    FROM gold.fact_sales AS s
    JOIN gold.dim_product AS p ON p.product_key = s.product_key
)
SELECT TOP (10) category_english, SUM(price) AS revenue_brl
FROM CategorySales
WHERE category_english IS NOT NULL AND UPPER(category_english) <> 'UNKNOWN'
GROUP BY category_english
ORDER BY revenue_brl DESC, category_english;
GO

-- Q3. Top ten sellers by item revenue and their average order review score.
-- Each order contributes at most one score per participating seller.
;WITH SellerRevenue AS
(
    SELECT TOP (10) s.seller_key, SUM(s.price) AS revenue_brl
    FROM gold.fact_sales AS s
    WHERE s.seller_key <> -1
    GROUP BY s.seller_key
    ORDER BY SUM(s.price) DESC, s.seller_key
),
SellerOrders AS
(
    SELECT DISTINCT s.order_id, s.seller_key
    FROM gold.fact_sales AS s
    JOIN SellerRevenue AS sr ON sr.seller_key = s.seller_key
),
OrderReviews AS
(
    SELECT order_id, AVG(CAST(review_score AS decimal(9,4))) AS order_review_score
    FROM gold.fact_reviews
    WHERE review_score BETWEEN 1 AND 5
    GROUP BY order_id
)
SELECT d.seller_id, sr.revenue_brl,
       COUNT_BIG(so.order_id) AS order_count,
       COUNT_BIG(r.order_review_score) AS reviewed_order_count,
       CAST(AVG(r.order_review_score) AS decimal(5,2)) AS average_review_score
FROM SellerRevenue AS sr
JOIN gold.dim_seller AS d ON d.seller_key = sr.seller_key
JOIN SellerOrders AS so ON so.seller_key = sr.seller_key
LEFT JOIN OrderReviews AS r ON r.order_id = so.order_id
GROUP BY d.seller_id, sr.seller_key, sr.revenue_brl
ORDER BY sr.revenue_brl DESC, sr.seller_key;
GO


-- Q4. Late delivery percentage by customer state, at order grain.
;WITH DeliveryOrders AS
(
    SELECT s.order_id, MIN(s.customer_key) AS customer_key,
           MIN(CONVERT(tinyint, s.is_late)) AS is_late
    FROM gold.fact_sales AS s
    JOIN gold.dim_order_status AS st ON st.order_status_key = s.order_status_key
    WHERE st.order_status = 'delivered'
    GROUP BY s.order_id
    HAVING COUNT_BIG(s.is_late) = COUNT_BIG(*)
       AND MIN(CONVERT(tinyint, s.is_late)) = MAX(CONVERT(tinyint, s.is_late))
       AND MIN(s.customer_key) = MAX(s.customer_key)
)
SELECT COALESCE(CASE WHEN c.customer_key <> -1
                     THEN NULLIF(UPPER(LTRIM(RTRIM(c.customer_state))), '') END, 'Unknown') AS customer_state,
       COUNT_BIG(*) AS eligible_delivered_orders,
       COUNT_BIG(CASE WHEN o.is_late = 1 THEN 1 END) AS late_orders,
       CAST(100.0 * COUNT_BIG(CASE WHEN o.is_late = 1 THEN 1 END)
            / NULLIF(COUNT_BIG(*), 0) AS decimal(6,2)) AS late_delivery_pct
FROM DeliveryOrders AS o
LEFT JOIN gold.dim_customer AS c ON c.customer_key = o.customer_key
GROUP BY COALESCE(CASE WHEN c.customer_key <> -1
                     THEN NULLIF(UPPER(LTRIM(RTRIM(c.customer_state))), '') END, 'Unknown')
ORDER BY late_delivery_pct DESC, customer_state;
GO

-- Q5. Average delivery days for the ten busiest known-state routes.
;WITH DeliveryOrders AS
(
    SELECT s.order_id, MIN(s.customer_key) AS customer_key,
           MIN(s.days_to_deliver) AS delivery_days
    FROM gold.fact_sales AS s
    JOIN gold.dim_order_status AS st ON st.order_status_key = s.order_status_key
    WHERE st.order_status = 'delivered'
    GROUP BY s.order_id
    HAVING COUNT_BIG(s.days_to_deliver) = COUNT_BIG(*)
       AND MIN(s.days_to_deliver) = MAX(s.days_to_deliver)
       AND MIN(s.days_to_deliver) >= 0
       AND MIN(s.customer_key) = MAX(s.customer_key)
),
OrderRoutes AS
(
    SELECT DISTINCT o.order_id, UPPER(LTRIM(RTRIM(se.seller_state))) AS seller_state,
           UPPER(LTRIM(RTRIM(c.customer_state))) AS customer_state,
           o.delivery_days
    FROM DeliveryOrders AS o
    JOIN gold.fact_sales AS s ON s.order_id = o.order_id
    JOIN gold.dim_customer AS c ON c.customer_key = o.customer_key
    JOIN gold.dim_seller AS se ON se.seller_key = s.seller_key
    WHERE NULLIF(LTRIM(RTRIM(se.seller_state)), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM(c.customer_state)), '') IS NOT NULL
      AND UPPER(LTRIM(RTRIM(se.seller_state))) <> 'UNKNOWN'
      AND UPPER(LTRIM(RTRIM(c.customer_state))) <> 'UNKNOWN'
      AND c.customer_key <> -1 AND se.seller_key <> -1
)
SELECT TOP (10) seller_state, customer_state, COUNT_BIG(*) AS delivered_orders,
       CAST(AVG(CAST(delivery_days AS decimal(12,4))) AS decimal(12,2)) AS average_delivery_days
FROM OrderRoutes
GROUP BY seller_state, customer_state
ORDER BY delivered_orders DESC, seller_state, customer_state;
GO


-- Q6. Payment mix by recorded amount. Installments are averaged per payment line.
;WITH PaymentMix AS
(
    SELECT COALESCE(t.payment_type, 'Unknown') AS payment_type,
           SUM(p.payment_value) AS payment_amount_brl,
           AVG(CAST(p.payment_installments AS decimal(12,4))) AS average_installments
    FROM gold.fact_payments AS p
    LEFT JOIN gold.dim_payment_type AS t ON t.payment_type_key = p.payment_type_key
    GROUP BY COALESCE(t.payment_type, 'Unknown')
)
SELECT payment_type, payment_amount_brl,
       CAST(100.0 * CAST(payment_amount_brl AS decimal(24,4))
            / NULLIF(CAST(SUM(payment_amount_brl) OVER () AS decimal(24,4)), 0)
            AS decimal(6,2)) AS payment_share_pct,
       CAST(average_installments AS decimal(12,2)) AS average_installments
FROM PaymentMix
ORDER BY payment_amount_brl DESC, payment_type;
GO

-- Q7. Repeat customer rate across all available sales, using the durable ID.
;WITH CustomerOrders AS
(
    SELECT c.customer_unique_id, COUNT_BIG(DISTINCT s.order_id) AS order_count
    FROM gold.fact_sales AS s
    JOIN gold.dim_customer AS c ON c.customer_key = s.customer_key
    WHERE c.customer_key <> -1 AND NULLIF(LTRIM(RTRIM(c.customer_unique_id)), '') IS NOT NULL
    GROUP BY c.customer_unique_id
)
SELECT COUNT_BIG(*) AS customers_with_orders,
       COUNT_BIG(CASE WHEN order_count > 1 THEN 1 END) AS repeat_customers,
       CAST(100.0 * COUNT_BIG(CASE WHEN order_count > 1 THEN 1 END)
            / NULLIF(COUNT_BIG(*), 0) AS decimal(6,2)) AS repeat_customer_rate_pct
FROM CustomerOrders;
GO


-- Q8. Observed review-score difference by delivery timing, at order grain.
;WITH DeliveryOrders AS
(
    SELECT s.order_id, MIN(s.customer_key) AS customer_key,
           MIN(CONVERT(tinyint, s.is_late)) AS is_late
    FROM gold.fact_sales AS s
    JOIN gold.dim_order_status AS st ON st.order_status_key = s.order_status_key
    WHERE st.order_status = 'delivered'
    GROUP BY s.order_id
    HAVING COUNT_BIG(s.is_late) = COUNT_BIG(*)
       AND MIN(CONVERT(tinyint, s.is_late)) = MAX(CONVERT(tinyint, s.is_late))
       AND MIN(s.customer_key) = MAX(s.customer_key)
),
OrderReviews AS
(
    SELECT order_id, AVG(CAST(review_score AS decimal(9,4))) AS order_review_score
    FROM gold.fact_reviews
    WHERE review_score BETWEEN 1 AND 5
    GROUP BY order_id
),
DeliveryTiming AS
(
    SELECT CASE WHEN o.is_late = 1 THEN 'Late' ELSE 'On time' END AS timing,
           r.order_review_score
    FROM DeliveryOrders AS o
    JOIN OrderReviews AS r ON r.order_id = o.order_id
)
SELECT timing_groups.timing, COUNT_BIG(d.order_review_score) AS reviewed_orders,
       CAST(AVG(d.order_review_score) AS decimal(5,2)) AS average_review_score
FROM (VALUES (1, 'Late'), (2, 'On time')) AS timing_groups(sort_order, timing)
LEFT JOIN DeliveryTiming AS d ON d.timing = timing_groups.timing
GROUP BY timing_groups.sort_order, timing_groups.timing
ORDER BY timing_groups.sort_order;

GO


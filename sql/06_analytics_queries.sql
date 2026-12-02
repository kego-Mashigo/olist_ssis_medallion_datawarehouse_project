/*
Olist Phase 6 | Run in SSMS after the successful Gold refresh.
Eight read-only analytics result sets. All amounts are in BRL.

Schema check (select and run this statement on its own in olist_dwh):
SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'gold'
ORDER BY TABLE_NAME, ORDINAL_POSITION;

Confirm the marked mappings for English category, state/geography,
delivery timestamps, payment installments and review score against your DDL.
If delivery timestamps are missing from Gold, publish the order purchase,
actual delivery and estimated delivery timestamps in Gold before Q4/Q5/Q8.
If a Gold order-grain fact is available, use it for #DeliveryOrders so
delivery coverage includes orders without item rows. Keep seller attribution
in Q5 at one row per order and seller state.

Sales revenue = item price before freight. Q1–Q3 use published sales rows
across statuses. Order counts in Q1 and Q7 cover orders represented in
fact_sales. Q6 uses recorded payment amounts and may differ from sales.
*/
USE olist_dwh;
GO
SET NOCOUNT ON;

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
    SELECT NULLIF(LTRIM(RTRIM(p.product_category_name_english)), '') AS category_english,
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

-- Shared delivery data for Q4, Q5 and Q8.
-- Expected mappings: actual and estimated delivery timestamps on fact_sales.
-- Delivery is on time through the end of the promised calendar date.
-- Compare item copies after grouping so a multi-item order contributes once.
DROP TABLE IF EXISTS #DeliveryOrders;

SELECT s.order_id,
       MIN(s.customer_key) AS customer_key,
       MIN(d.full_date) AS purchase_date,
       MIN(CAST(s.order_delivered_customer_date AS date)) AS delivered_date,
       MIN(CAST(s.order_estimated_delivery_date AS date)) AS estimated_date
INTO #DeliveryOrders
FROM gold.fact_sales AS s
LEFT JOIN gold.dim_date AS d ON d.date_key = s.date_key
GROUP BY s.order_id
HAVING MIN(s.order_delivered_customer_date) IS NOT NULL
   AND MIN(CAST(s.order_delivered_customer_date AS date))
       = MAX(CAST(s.order_delivered_customer_date AS date))
   AND (MIN(s.order_estimated_delivery_date) IS NULL OR
        MIN(CAST(s.order_estimated_delivery_date AS date))
        = MAX(CAST(s.order_estimated_delivery_date AS date)))
   AND MIN(s.customer_key) = MAX(s.customer_key)
   AND (MIN(d.full_date) IS NULL OR MIN(d.full_date) = MAX(d.full_date));
GO

-- Q4. Late delivery percentage among delivered orders with a promised date.
-- State mapping assumes geography_key on customer and [state] on geography.
SELECT COALESCE(NULLIF(LTRIM(RTRIM(g.[state])), ''), 'Unknown') AS customer_state,
       COUNT_BIG(*) AS eligible_delivered_orders,
       COUNT_BIG(CASE WHEN o.delivered_date > o.estimated_date THEN 1 END) AS late_orders,
       CAST(100.0 * COUNT_BIG(CASE WHEN o.delivered_date > o.estimated_date THEN 1 END)
            / NULLIF(COUNT_BIG(*), 0) AS decimal(6,2)) AS late_delivery_pct
FROM #DeliveryOrders AS o
LEFT JOIN gold.dim_customer AS c ON c.customer_key = o.customer_key
LEFT JOIN gold.dim_geography AS g ON g.geography_key = c.geography_key
WHERE o.estimated_date IS NOT NULL
GROUP BY COALESCE(NULLIF(LTRIM(RTRIM(g.[state])), ''), 'Unknown')
ORDER BY late_delivery_pct DESC, customer_state;
GO

-- Q5. Average calendar days from purchase to delivery on the 10 busiest
-- known-state routes, ranked by distinct delivered orders on each route.
;WITH OrderRoutes AS
(
    SELECT DISTINCT o.order_id, sg.[state] AS seller_state, cg.[state] AS customer_state,
           DATEDIFF(day, o.purchase_date, o.delivered_date) AS delivery_days
    FROM #DeliveryOrders AS o
    JOIN gold.fact_sales AS s ON s.order_id = o.order_id
    JOIN gold.dim_customer AS c ON c.customer_key = o.customer_key
    JOIN gold.dim_geography AS cg ON cg.geography_key = c.geography_key
    JOIN gold.dim_seller AS se ON se.seller_key = s.seller_key
    JOIN gold.dim_geography AS sg ON sg.geography_key = se.geography_key
    WHERE o.purchase_date IS NOT NULL AND o.delivered_date >= o.purchase_date
      AND NULLIF(LTRIM(RTRIM(sg.[state])), '') IS NOT NULL
      AND NULLIF(LTRIM(RTRIM(cg.[state])), '') IS NOT NULL
      AND UPPER(LTRIM(RTRIM(sg.[state]))) <> 'UNKNOWN'
      AND UPPER(LTRIM(RTRIM(cg.[state]))) <> 'UNKNOWN'
      AND cg.geography_key <> -1 AND sg.geography_key <> -1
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
;WITH OrderReviews AS
(
    SELECT order_id, AVG(CAST(review_score AS decimal(9,4))) AS order_review_score
    FROM gold.fact_reviews
    WHERE review_score BETWEEN 1 AND 5
    GROUP BY order_id
),
DeliveryTiming AS
(
    SELECT CASE WHEN o.delivered_date > o.estimated_date THEN 'Late' ELSE 'On time' END AS timing,
           r.order_review_score
    FROM #DeliveryOrders AS o
    JOIN OrderReviews AS r ON r.order_id = o.order_id
    WHERE o.estimated_date IS NOT NULL
)
SELECT timing_groups.timing, COUNT_BIG(d.order_review_score) AS reviewed_orders,
       CAST(AVG(d.order_review_score) AS decimal(5,2)) AS average_review_score
FROM (VALUES (1, 'Late'), (2, 'On time')) AS timing_groups(sort_order, timing)
LEFT JOIN DeliveryTiming AS d ON d.timing = timing_groups.timing
GROUP BY timing_groups.sort_order, timing_groups.timing
ORDER BY timing_groups.sort_order;

DROP TABLE IF EXISTS #DeliveryOrders;
GO

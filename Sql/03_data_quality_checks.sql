-- ============================================================================
-- File: sql/03_data_quality_checks.sql
-- Purpose: Day 2 Data Quality Audit across raw Olist tables
-- ============================================================================

-- 1. AUDIT ORDER STATUSES
-- Verify share of 'delivered' orders vs. canceled/unavailable/in-transit
SELECT
    order_status,
    COUNT(*) AS order_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM raw.orders
GROUP BY order_status
ORDER BY order_count DESC;


-- 2. AUDIT CUSTOMER IDENTITY GRAIN
-- Confirm repeat buyers exist under customer_unique_id vs. per-order customer_id
SELECT
    COUNT(*) AS total_customer_rows,
    COUNT(DISTINCT customer_id) AS distinct_order_customer_ids,
    COUNT(DISTINCT customer_unique_id) AS distinct_real_customers,
    COUNT(DISTINCT customer_id) - COUNT(DISTINCT customer_unique_id) AS repeat_order_instances
FROM raw.customers;


-- 3. AUDIT PRIMARY KEYS & DUPLICATES ACROSS TABLES
SELECT 'raw.orders (order_id)' AS check_target,
       COUNT(*) AS total_rows,
       COUNT(DISTINCT order_id) AS distinct_keys,
       COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows
FROM raw.orders
UNION ALL
SELECT 'raw.customers (customer_id)',
       COUNT(*),
       COUNT(DISTINCT customer_id),
       COUNT(*) - COUNT(DISTINCT customer_id)
FROM raw.customers
UNION ALL
SELECT 'raw.products (product_id)',
       COUNT(*),
       COUNT(DISTINCT product_id),
       COUNT(*) - COUNT(DISTINCT product_id)
FROM raw.products
UNION ALL
SELECT 'raw.sellers (seller_id)',
       COUNT(*),
       COUNT(DISTINCT seller_id),
       COUNT(*) - COUNT(DISTINCT seller_id)
FROM raw.sellers
UNION ALL
SELECT 'raw.order_reviews (review_id)',
       COUNT(*),
       COUNT(DISTINCT review_id),
       COUNT(*) - COUNT(DISTINCT review_id)
FROM raw.order_reviews
UNION ALL
SELECT 'raw.geolocation (zip_prefix)',
       COUNT(*),
       COUNT(DISTINCT geolocation_zip_code_prefix),
       COUNT(*) - COUNT(DISTINCT geolocation_zip_code_prefix)
FROM raw.geolocation;


-- 4. AUDIT MISSING TIMESTAMPS IN raw.orders
-- Break down nulls by order_status to separate expected vs. anomalous nulls
SELECT
    order_status,
    COUNT(*) AS total_orders,
    COUNT(*) FILTER (WHERE order_purchase_timestamp IS NULL) AS missing_purchase_ts,
    COUNT(*) FILTER (WHERE order_approved_at IS NULL) AS missing_approved_ts,
    COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL) AS missing_carrier_ts,
    COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS missing_delivery_ts,
    COUNT(*) FILTER (WHERE order_estimated_delivery_date IS NULL) AS missing_estimated_ts
FROM raw.orders
GROUP BY order_status
ORDER BY total_orders DESC;


-- 5. CHECK ITEM REVENUE VS. PAYMENT TOTAL DISCREPANCIES
-- Pre-aggregate child tables to order_id grain before joining to prevent row multiplication
WITH item_summary AS (
    SELECT
        order_id,
        SUM(price) AS item_revenue,
        SUM(freight_value) AS freight_total,
        SUM(price + freight_value) AS gross_item_plus_freight,
        COUNT(*) AS items_count
    FROM raw.order_items
    GROUP BY order_id
),
payment_summary AS (
    SELECT
        order_id,
        SUM(payment_value) AS payment_total,
        COUNT(*) AS payment_rows
    FROM raw.order_payments
    GROUP BY order_id
),
reconciled AS (
    SELECT
        o.order_id,
        o.order_status,
        COALESCE(i.item_revenue, 0) AS item_revenue,
        COALESCE(i.freight_total, 0) AS freight_total,
        COALESCE(i.gross_item_plus_freight, 0) AS gross_item_plus_freight,
        COALESCE(p.payment_total, 0) AS payment_total,
        COALESCE(p.payment_total, 0) - COALESCE(i.gross_item_plus_freight, 0) AS diff_amount
    FROM raw.orders o
    LEFT JOIN item_summary i USING (order_id)
    LEFT JOIN payment_summary p USING (order_id)
    WHERE o.order_status = 'delivered'
)
SELECT
    CASE
        WHEN item_revenue = 0 THEN 'Missing order_items'
        WHEN payment_total = 0 THEN 'Missing order_payments'
        WHEN ABS(diff_amount) <= 0.01 THEN 'Exact match (within 0.01)'
        ELSE 'Discrepancy (> 0.01)'
    END AS reconciliation_status,
    COUNT(*) AS delivered_orders,
    ROUND(SUM(gross_item_plus_freight), 2) AS sum_item_plus_freight,
    ROUND(SUM(payment_total), 2) AS sum_payments,
    ROUND(SUM(diff_amount), 2) AS net_difference
FROM reconciled
GROUP BY 1
ORDER BY delivered_orders DESC;


-- 6. CHECK MULTI-CATEGORY ORDERS
-- Verify how many delivered orders contain more than one distinct product category
SELECT
    category_count,
    COUNT(*) AS orders_count
FROM (
    SELECT
        oi.order_id,
        COUNT(DISTINCT COALESCE(p.product_category_name, 'uncategorized')) AS category_count
    FROM raw.order_items oi
    JOIN raw.orders o ON o.order_id = oi.order_id
    LEFT JOIN raw.products p ON p.product_id = oi.product_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.order_id
) sub
GROUP BY category_count
ORDER BY category_count;
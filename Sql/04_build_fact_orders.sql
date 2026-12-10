-- ============================================================================
-- File: sql/04_build_fact_orders.sql
-- Purpose: Day 3 Build validated order-grain fact view & item-grain companion
-- ============================================================================

-- 1. ORDER-GRAIN FACT VIEW (1 row per valid delivered order)
CREATE OR REPLACE VIEW analytics.fact_orders AS
WITH item_summary AS (
    SELECT
        order_id,
        SUM(price) AS item_revenue,
        SUM(freight_value) AS freight_total,
        SUM(price + freight_value) AS order_revenue,
        COUNT(*) AS items_count
    FROM raw.order_items
    GROUP BY order_id
),
payment_summary AS (
    SELECT
        order_id,
        SUM(payment_value) AS payment_total
    FROM raw.order_payments
    GROUP BY order_id
),
primary_category AS (
    -- Deterministic rule: pick the category of the highest-priced item in the order
    SELECT DISTINCT ON (oi.order_id)
        oi.order_id,
        COALESCE(
            pct.product_category_name_english,
            p.product_category_name,
            'uncategorized'
        ) AS product_category_english
    FROM raw.order_items oi
    LEFT JOIN raw.products p
        ON p.product_id = oi.product_id
    LEFT JOIN raw.product_category_name_translation pct
        ON pct.product_category_name = p.product_category_name
    ORDER BY oi.order_id, oi.price DESC, oi.order_item_id ASC
)
SELECT
    o.order_id,
    c.customer_unique_id,
    o.order_purchase_timestamp AS order_purchase_ts,
    o.order_purchase_timestamp::date AS order_date,
    i.order_revenue,
    i.item_revenue,
    i.freight_total,
    COALESCE(ps.payment_total, 0) AS payment_total,
    i.items_count,
    c.customer_state,
    pc.product_category_english
FROM raw.orders o
JOIN raw.customers c
    ON c.customer_id = o.customer_id
JOIN item_summary i
    ON i.order_id = o.order_id
LEFT JOIN payment_summary ps
    ON ps.order_id = o.order_id
LEFT JOIN primary_category pc
    ON pc.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp IS NOT NULL;


-- 2. ITEM-GRAIN FACT VIEW (Recommended by guide for exact category charts)
CREATE OR REPLACE VIEW analytics.fact_order_items AS
SELECT
    oi.order_id,
    oi.order_item_id,
    c.customer_unique_id,
    o.order_purchase_timestamp::date AS order_date,
    c.customer_state,
    oi.product_id,
    oi.seller_id,
    COALESCE(
        pct.product_category_name_english,
        p.product_category_name,
        'uncategorized'
    ) AS product_category_english,
    oi.price AS item_price,
    oi.freight_value,
    (oi.price + oi.freight_value) AS line_total
FROM raw.order_items oi
JOIN raw.orders o
    ON o.order_id = oi.order_id
JOIN raw.customers c
    ON c.customer_id = o.customer_id
LEFT JOIN raw.products p
    ON p.product_id = oi.product_id
LEFT JOIN raw.product_category_name_translation pct
    ON pct.product_category_name = p.product_category_name
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp IS NOT NULL;


-- ============================================================================
-- 3. MANDATORY DAY 3 VALIDATION QUERIES
-- ============================================================================

-- Check A: Total rows MUST equal distinct order_id count (zero row multiplication)
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS distinct_orders,
    COUNT(DISTINCT customer_unique_id) AS unique_customers,
    ROUND(SUM(order_revenue), 2) AS total_order_revenue,
    ROUND(SUM(payment_total), 2) AS total_payment_value
FROM analytics.fact_orders;

-- Check B: Verify zero NULLs in critical grouping/key fields
SELECT
    COUNT(*) FILTER (WHERE order_id IS NULL) AS null_order_id,
    COUNT(*) FILTER (WHERE customer_unique_id IS NULL) AS null_customer_id,
    COUNT(*) FILTER (WHERE order_date IS NULL) AS null_order_date,
    COUNT(*) FILTER (WHERE order_revenue IS NULL OR order_revenue <= 0) AS invalid_revenue
FROM analytics.fact_orders;
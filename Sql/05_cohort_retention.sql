-- ============================================================================
-- File: sql/05_cohort_retention.sql (Part 1: Day 4 Cohort Activity Dataset)
-- Purpose: Assign customer acquisition cohorts and count activity for months 0-12
-- ============================================================================

CREATE OR REPLACE VIEW analytics.cohort_activity AS
WITH customer_cohorts AS (
    -- Step 1: Identify each unique customer's acquisition month (first delivered order)
    SELECT
        customer_unique_id,
        MIN(DATE_TRUNC('month', order_date))::date AS cohort_month
    FROM analytics.fact_orders
    GROUP BY customer_unique_id
),
order_activity AS (
    -- Step 2: Map every delivered order to the customer's cohort and calendar month index
    SELECT
        c.cohort_month,
        DATE_TRUNC('month', f.order_date)::date AS order_month,
        (
            (EXTRACT(YEAR FROM DATE_TRUNC('month', f.order_date)) - EXTRACT(YEAR FROM c.cohort_month)) * 12
            + (EXTRACT(MONTH FROM DATE_TRUNC('month', f.order_date)) - EXTRACT(MONTH FROM c.cohort_month))
        )::int AS month_number,
        f.customer_unique_id,
        f.order_id,
        f.order_revenue
    FROM analytics.fact_orders f
    JOIN customer_cohorts c
        ON c.customer_unique_id = f.customer_unique_id
)
-- Step 3: Aggregate distinct active customers and revenue per cohort and month index (0-12)
SELECT
    cohort_month,
    month_number,
    COUNT(DISTINCT customer_unique_id) AS active_customers,
    COUNT(DISTINCT order_id) AS cohort_orders,
    ROUND(SUM(order_revenue), 2) AS cohort_revenue
FROM order_activity
WHERE month_number BETWEEN 0 AND 12
GROUP BY cohort_month, month_number
ORDER BY cohort_month, month_number;


-- ============================================================================
-- DAY 4 VALIDATION QUERIES
-- ============================================================================

-- Check A: Confirm month_number stays strictly within 0 to 12 (no negative indexes)
SELECT
    MIN(month_number) AS min_month_idx,
    MAX(month_number) AS max_month_idx,
    COUNT(*) AS total_cohort_month_rows
FROM analytics.cohort_activity;

-- Check B: Verify sum of Month 0 active_customers equals total unique customers in fact_orders
SELECT
    (SELECT SUM(active_customers) FROM analytics.cohort_activity WHERE month_number = 0) AS sum_m0_customers,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM analytics.fact_orders) AS total_fact_customers;

-- Check C: Preview early cohorts across months 0 to 5
SELECT
    cohort_month,
    month_number,
    active_customers,
    cohort_orders,
    cohort_revenue
FROM analytics.cohort_activity
WHERE month_number <= 5
ORDER BY cohort_month, month_number
LIMIT 25;


-- ============================================================================
-- File: sql/05_cohort_retention.sql (Part 2: Day 5 Cohort Retention Output)
-- Purpose: Calculate customer & revenue retention rates (months 0-12) and validate
-- ============================================================================

CREATE OR REPLACE VIEW analytics.cohort_retention AS
WITH cohort_base AS (
    -- Extract Month 0 headcount and initial acquisition revenue for each cohort
    SELECT
        cohort_month,
        active_customers AS cohort_size,
        cohort_revenue AS initial_cohort_revenue
    FROM analytics.cohort_activity
    WHERE month_number = 0
)
SELECT
    ca.cohort_month,
    TO_CHAR(ca.cohort_month, 'YYYY-MM') AS cohort_label,
    ca.month_number,
    ca.active_customers,
    cb.cohort_size,
    -- Stored as decimal (0.0000 to 1.0000) so Power BI % formatting displays cleanly
    ROUND(ca.active_customers::numeric / NULLIF(cb.cohort_size, 0), 4) AS retention_rate,
    ca.cohort_revenue,
    cb.initial_cohort_revenue,
    ROUND(ca.cohort_revenue::numeric / NULLIF(cb.initial_cohort_revenue, 0), 4) AS revenue_retention_rate
FROM analytics.cohort_activity ca
JOIN cohort_base cb
    ON cb.cohort_month = ca.cohort_month
ORDER BY ca.cohort_month, ca.month_number;


-- ============================================================================
-- DAY 5 MANDATORY VALIDATION QUERIES
-- ============================================================================

-- Check A: Month 0 MUST equal 1.0000 (100%) retention for every non-empty cohort,
-- and customer retention must never exceed 1.0000 (100%)
SELECT
    COUNT(*) FILTER (WHERE month_number = 0 AND retention_rate <> 1.0000) AS invalid_m0_customer_rows,
    COUNT(*) FILTER (WHERE month_number = 0 AND revenue_retention_rate <> 1.0000) AS invalid_m0_revenue_rows,
    MAX(retention_rate) AS max_customer_retention,
    MAX(revenue_retention_rate) AS max_revenue_retention
FROM analytics.cohort_retention;

-- Check B: Preview pivoted 12-month customer retention matrix (%) in DBeaver
-- Unobserved future months remain NULL (never coerced to 0%)
SELECT
    cohort_label,
    MAX(cohort_size) AS cohort_size,
    MAX(CASE WHEN month_number = 0  THEN ROUND(retention_rate * 100, 2) END) AS "M0",
    MAX(CASE WHEN month_number = 1  THEN ROUND(retention_rate * 100, 2) END) AS "M1",
    MAX(CASE WHEN month_number = 2  THEN ROUND(retention_rate * 100, 2) END) AS "M2",
    MAX(CASE WHEN month_number = 3  THEN ROUND(retention_rate * 100, 2) END) AS "M3",
    MAX(CASE WHEN month_number = 4  THEN ROUND(retention_rate * 100, 2) END) AS "M4",
    MAX(CASE WHEN month_number = 5  THEN ROUND(retention_rate * 100, 2) END) AS "M5",
    MAX(CASE WHEN month_number = 6  THEN ROUND(retention_rate * 100, 2) END) AS "M6",
    MAX(CASE WHEN month_number = 7  THEN ROUND(retention_rate * 100, 2) END) AS "M7",
    MAX(CASE WHEN month_number = 8  THEN ROUND(retention_rate * 100, 2) END) AS "M8",
    MAX(CASE WHEN month_number = 9  THEN ROUND(retention_rate * 100, 2) END) AS "M9",
    MAX(CASE WHEN month_number = 10 THEN ROUND(retention_rate * 100, 2) END) AS "M10",
    MAX(CASE WHEN month_number = 11 THEN ROUND(retention_rate * 100, 2) END) AS "M11",
    MAX(CASE WHEN month_number = 12 THEN ROUND(retention_rate * 100, 2) END) AS "M12"
FROM analytics.cohort_retention
GROUP BY cohort_label
ORDER BY cohort_label;
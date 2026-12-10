-- ============================================================================
-- File: sql/06_rfm_segmentation.sql (Part 1: Day 6 Raw Customer RFM)
-- Purpose: Set fixed snapshot date and compute raw R, F, M per customer
-- ============================================================================

CREATE OR REPLACE VIEW analytics.rfm_raw AS
WITH snapshot AS (
    -- Fixed reference date: 1 day after the final delivered order in Olist
    SELECT (MAX(order_date) + INTERVAL '1 day')::date AS snapshot_date
    FROM analytics.fact_orders
)
SELECT
    f.customer_unique_id,
    s.snapshot_date,
    (s.snapshot_date - MAX(f.order_date)) AS recency_days,
    COUNT(DISTINCT f.order_id) AS frequency,
    ROUND(SUM(f.order_revenue), 2) AS monetary
FROM analytics.fact_orders f
CROSS JOIN snapshot s
GROUP BY f.customer_unique_id, s.snapshot_date;


-- ============================================================================
-- DAY 6 VALIDATION QUERIES
-- ============================================================================

-- Check A: Confirm 1 row per customer_unique_id and exact revenue reconciliation
SELECT
    COUNT(*) AS rfm_rows,
    COUNT(DISTINCT customer_unique_id) AS distinct_customers,
    MIN(snapshot_date) AS fixed_snapshot_date,
    ROUND(SUM(monetary), 2) AS total_rfm_revenue,
    (SELECT ROUND(SUM(order_revenue), 2) FROM analytics.fact_orders) AS total_fact_revenue
FROM analytics.rfm_raw;

-- Check B: Inspect min, median, average, and max for R, F, and M
SELECT
    MIN(recency_days) AS min_recency,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY recency_days) AS median_recency,
    MAX(recency_days) AS max_recency,
    MIN(frequency) AS min_frequency,
    MAX(frequency) AS max_frequency,
    MIN(monetary) AS min_monetary,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY monetary) AS median_monetary,
    MAX(monetary) AS max_monetary
FROM analytics.rfm_raw;

-- Check C: Preview repeat-order distribution (prepares for Day 7 NTILE tie inspection)
SELECT
    frequency,
    COUNT(*) AS customer_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_customers
FROM analytics.rfm_raw
GROUP BY frequency
ORDER BY frequency;



-- ============================================================================
-- File: sql/06_rfm_segmentation.sql (Part 2: Day 7 RFM Scores & Segments)
-- Purpose: Score R, F, M (1-5) with tie-adjusted Frequency and map 5 segments
-- ============================================================================

CREATE OR REPLACE VIEW analytics.dim_customer_rfm AS
WITH scored AS (
    SELECT
        customer_unique_id,
        snapshot_date,
        recency_days,
        frequency,
        monetary,
        -- Recency reversed: fewer days since last purchase = higher score (5)
        NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
        -- Raw NTILE(5) retained to document the 97% one-time buyer tie behavior
        NTILE(5) OVER (ORDER BY frequency ASC, monetary ASC) AS f_ntile_raw,
        -- Rule-adjusted Frequency score (1 to 5)
        CASE
            WHEN frequency = 1 THEN 1
            WHEN frequency = 2 THEN 3
            WHEN frequency = 3 THEN 4
            ELSE 5
        END AS f_score,
        -- Monetary ascending: higher cumulative spend = higher score (5)
        NTILE(5) OVER (ORDER BY monetary ASC) AS m_score
    FROM analytics.rfm_raw
)
SELECT
    customer_unique_id,
    snapshot_date,
    recency_days,
    frequency,
    monetary,
    r_score,
    f_score,
    m_score,
    f_ntile_raw,
    CONCAT(r_score, f_score, m_score) AS rfm_cell,
    CASE
        WHEN r_score >= 4 AND frequency >= 2 AND m_score >= 4 THEN 'Champions'
        WHEN r_score >= 3 AND frequency >= 2 THEN 'Loyal Customers'
        WHEN r_score >= 4 AND frequency = 1 THEN 'Potential Loyalists'
        WHEN r_score <= 2 AND (frequency >= 2 OR m_score >= 4) THEN 'At Risk'
        ELSE 'Hibernating / Lost'
    END AS customer_segment
FROM scored;


-- ============================================================================
-- DAY 7 MANDATORY VALIDATION QUERIES
-- ============================================================================

-- Check A: Confirm 1 row per customer_unique_id (93,358) and zero null segments
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT customer_unique_id) AS distinct_customers,
    COUNT(*) FILTER (WHERE customer_segment IS NULL) AS null_segments
FROM analytics.dim_customer_rfm;

-- Check B: Verify lower recency_days corresponds to a higher r_score (5 -> 1)
SELECT
    r_score,
    COUNT(*) AS customers,
    MIN(recency_days) AS min_recency_days,
    MAX(recency_days) AS max_recency_days
FROM analytics.dim_customer_rfm
GROUP BY r_score
ORDER BY r_score DESC;

-- Check C: Compare customer counts and revenue share across the 5 segments
SELECT
    customer_segment,
    COUNT(*) AS customer_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS customer_share_pct,
    ROUND(AVG(recency_days), 1) AS avg_recency_days,
    ROUND(AVG(frequency), 2) AS avg_frequency,
    ROUND(AVG(monetary), 2) AS avg_monetary,
    ROUND(SUM(monetary), 2) AS total_revenue,
    ROUND(SUM(monetary) * 100.0 / SUM(SUM(monetary)) OVER (), 2) AS revenue_share_pct
FROM analytics.dim_customer_rfm
GROUP BY customer_segment
ORDER BY total_revenue DESC;
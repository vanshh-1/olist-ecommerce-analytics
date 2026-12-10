@'
# Olist E-Commerce Analytics — Data Quality & Modeling Methodology

## 1. Warehouse Architecture & Schema Separation
- **`raw` schema:** Immutable landing zone mirroring the 9 source CSVs with explicit PostgreSQL data types (`NUMERIC(10, 2)` for BRL monetary fields, `TIMESTAMP` for event timestamps, `VARCHAR` for IDs and 5-digit CEP zip prefixes).
- **`analytics` schema:** Downstream star-schema tables and analytical views (`fact_orders`, dimensions) constructed from audited `raw` tables.

## 2. Order Status Filtering Policy
- **Realized Revenue, LTV & Retention (`order_status = 'delivered'`):** All financial KPIs—including Realized GMV/Revenue, Average Order Value (AOV), Customer Lifetime Value (LTV), and Repeat Purchase / Cohort Retention—strictly filter to `delivered` orders (96,478 orders; 97.02% of all records).
- **Lost Demand Tracking (`order_status IN ('canceled', 'unavailable')`):** Tracked separately as cancellation rate (625 orders; 0.63%) and stockout/unavailability rate (609 orders; 0.61%), excluded from realized revenue and LTV denominators.
- **In-Flight Orders (`shipped`, `invoiced`, `processing`, `approved`, `created`):** Retained in `analytics.fact_orders` (1,729 orders; 1.74%) for operational pipeline reporting, excluded from realized revenue.

## 3. Day 2 Data Quality Audit Findings & Modeling Rules

### A. Customer Identity Grain
- `raw.customers` contains **99,441** rows (`customer_id` is 1:1 with `raw.orders`), while `customer_unique_id` identifies **96,096** distinct buyers (**3,345** repeat order instances).
- **Rule:** Join `raw.orders` to `raw.customers` on `customer_id`, but always aggregate on `customer_unique_id` when computing customer counts, retention cohorts, and LTV.

### B. Primary Key Uniqueness & Deduplication
- `raw.orders` (99,441), `raw.customers` (99,441), `raw.products` (32,951), and `raw.sellers` (3,095) have **0 duplicate keys**.
- `raw.order_reviews` has **814 duplicate `review_id` rows** (99,224 rows across 98,410 distinct `review_id`s) where a single survey spans multiple orders.
- `raw.geolocation` has **981,148 duplicate zip-prefix rows** (1,000,163 rows across 19,015 distinct `geolocation_zip_code_prefix` values).
- **Rule:** Pre-aggregate `raw.order_reviews` to `order_id` grain (average `review_score`, latest `review_answer_timestamp`) and deduplicate `raw.geolocation` to 1 row per `geolocation_zip_code_prefix` before joining to `analytics.fact_orders`.

### C. Timestamp Completeness & Delivery Metrics
- `order_purchase_timestamp` is **100% populated** across all 99,441 orders.
- Among the 96,478 `delivered` orders, **14** lack `order_approved_at`, **2** lack `order_delivered_carrier_date`, and **8** lack `order_delivered_customer_date`.
- **Rule:** Preserve raw timestamps without synthetic imputation; guard delivery-duration and on-time delivery calculations against `NULL` delivery dates.

### D. Item Revenue vs. Payment Reconciliation
- Among 96,478 `delivered` orders:
  - **96,178 orders (99.69%)** reconcile within `R$ 0.01` (`R$ 15,369,539.72` item+freight vs. `R$ 15,369,539.06` payments).
  - **299 orders (0.31%)** show discrepancies `> R$ 0.01` (`R$ 50,090.57` item+freight vs. `R$ 52,922.71` payments; net difference `+R$ 2,832.14` due to installment interest/voucher rounding).
  - **1 order** (`R$ 143.46` item+freight) has no matching row in `raw.order_payments`.
- **Rule:** Pre-aggregate `raw.order_items` and `raw.order_payments` independently to `order_id` grain in separate CTEs before joining to `raw.orders` to eliminate Cartesian row multiplication, storing both `gross_order_value` (item price + freight) and `total_payment_value` on `analytics.fact_orders`.

### E. Multi-Category Order Grain
- Among `delivered` orders, **95,698 (99.19%)** contain 1 product category, **762 (0.79%)** contain 2 categories, and **18 (0.02%)** contain 3 categories (**780** multi-category orders).
- **Rule:** Maintain order-level grain (`1 row = 1 order_id`) in `analytics.fact_orders`, and use item-level joins (`raw.order_items`) when analyzing category-level revenue breakdowns so multi-category orders are attributed accurately without double-counting order totals.

## 4. Day 3 Analytical Views & Transformation Rules
- **Order-Grain Fact (`analytics.fact_orders`):** Strictly 1 row per delivered order (96,478 rows; `order_status = 'delivered'` and `order_purchase_timestamp IS NOT NULL`).
- **Revenue Formula (`order_revenue`):** Defined as `SUM(price + freight_value)` from `raw.order_items`, stored alongside pre-aggregated `payment_total` from `raw.order_payments`.
- **Deterministic Primary Category Rule:** Uses `DISTINCT ON (order_id)` ordered by `price DESC, order_item_id ASC` so multi-category orders map deterministically to their highest-priced item's English category (`product_category_name_english`, falling back to Portuguese `product_category_name`, then `'uncategorized'`).
- **Item-Grain Companion (`analytics.fact_order_items`):** Retained at `(order_id, order_item_id)` grain (110,197 delivered items) for exact multi-category revenue breakdowns without double-counting.
- **Geolocation Exclusion:** `raw.geolocation` is excluded from `fact_orders` and `fact_order_items` to avoid 981,148 duplicate zip-prefix rows; state-level geography (`customer_state`) is sourced directly from `raw.customers`.

## 5. Day 4 & Day 5 Cohort Retention Views (`analytics.cohort_activity` & `analytics.cohort_retention`)
- **Acquisition Cohort Definition (`cohort_month`):** Assigned to each `customer_unique_id` as the first day of the calendar month (`DATE_TRUNC('month', MIN(order_date))`) of their earliest delivered order.
- **Elapsed Month Index (`month_number`):** Tracks elapsed calendar months since acquisition (`0` = acquisition month through `12` = 12 months post-acquisition) in `analytics.cohort_activity`.
- **Retention & Revenue Retention Formulas (`analytics.cohort_retention`):**
  - `customer_retention_pct`: `active_customers * 100.0 / cohort_size` (anchored at `100.00%` in `month_number = 0`).
  - `revenue_retention_pct`: `cohort_revenue * 100.0 / cohort_m0_revenue` (compares recurring cohort revenue in `month_number` against initial Month 0 acquisition revenue).
- **BI Matrix Formatting:** Stored in long format (`cohort_label` formatted as `YYYY-MM`) to support Power BI Matrix heatmap visuals.

## 6. Day 6 & Day 7 Customer RFM Segmentation (`sql/06_rfm_segmentation.sql`)

### A. Base Population & Metric Definitions (Part 1)
- **Order Filter & Grain:** Aggregates delivered orders (`order_status = 'delivered'`) to `customer_unique_id` grain (**93,358 unique delivered customers** out of 96,096 total customers).
- **Deterministic Reference Date (`snapshot_date`):** Anchored to `MAX(order_purchase_ts)::DATE + INTERVAL '1 day'` (`2018-09-04` in the Olist dataset) rather than `CURRENT_DATE` so `recency_days` remains reproducible across runs.
- **Metric Formulas:**
  - `recency_days`: `snapshot_date - MAX(order_date)` (days since last delivered order; lower is better).
  - `frequency`: `COUNT(DISTINCT order_id)` (total delivered orders per person).
  - `monetary`: `SUM(order_revenue)` (`SUM(price + freight_value)` in BRL across delivered orders).

### B. Scoring Rules & Handling the 97% Frequency Tie (Part 2)
- **Recency (`r_score`):** `NTILE(5) OVER (ORDER BY recency_days DESC)` — Customers with the fewest days since their last order receive `5`; most lapsed buyers receive `1`.
- **Frequency (`f_score` — Rule-Adjusted):** Because **90,557 of 93,358 customers (97.00%)** placed only `1` order, raw `NTILE(5)` would arbitrarily assign ~15,870 one-time buyers the maximum score (`5`). To separate one-time buyers from repeat purchasers while keeping raw `NTILE(5) OVER (ORDER BY frequency ASC)` in `f_ntile_raw` for auditability:
  - `1` = 1 order (90,557 customers; 97.00%)
  - `3` = 2 orders (2,573 customers; 2.76%)
  - `4` = 3 orders (181 customers; 0.19%)
  - `5` = 4+ orders (47 customers; 0.05%)
- **Monetary (`m_score`):** `NTILE(5) OVER (ORDER BY monetary ASC)` — Top 20% of cumulative spenders receive `5`; bottom 20% receive `1`.

### C. Deterministic Business Segment Mapping (`customer_segment`)
Customers are classified sequentially using top-to-bottom `CASE` precedence:

| Priority | Segment | CASE Threshold Rule | Business Signal & Recommended Action |
| :---: | :--- | :--- | :--- |
| **1** | **Champions** | `r_score >= 4 AND frequency >= 2 AND m_score >= 4` | Recent, repeat, high-spend buyers; reward with VIP loyalty perks and referral incentives. |
| **2** | **Loyal Customers** | `r_score >= 3 AND frequency >= 2` | Active or mid-recency repeat buyers; target with personalized cross-sell recommendations. |
| **3** | **Potential Loyalists** | `r_score >= 4 AND frequency = 1` | Recent first-time buyers; run a post-purchase onboarding campaign to drive a second order. |
| **4** | **At Risk** | `r_score <= 2 AND (frequency >= 2 OR m_score >= 4)` | Lapsed repeat buyers or high-value spenders; prioritize for targeted win-back offers. |
| **5** | **Hibernating / Lost** | `ELSE` (`r_score <= 3 AND frequency = 1 AND m_score <= 3`) | Older one-time buyers with low-to-moderate spend; limit to low-cost automated reactivation means. |
'@ | Set-Content -Path methodology.md -Encoding UTF8

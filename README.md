# Olist Brazilian E-Commerce: Customer Retention, Cohort & RFM Analytics

**Author:** Vansh | [GitHub (@vanshh-1)](https://github.com/vanshh-1)

An end-to-end customer analytics project built on the **Olist Brazilian E-Commerce dataset** using **PostgreSQL**, **DBeaver**, **Python**, and **Power BI Desktop**. The pipeline transforms multi-table transactional records into a star-schema semantic model to diagnose repeat-purchase behavior, track 12-month customer and revenue retention, and segment customers for targeted lifecycle campaigns.

---

## Key Business Findings

* **Scale & Baseline KPIs:** Across `96,478` delivered orders (`2016-09` to `2018-08`), Olist generated **R\$ 15,419,773.75** in total order revenue (`price + freight_value`) from **`93,358` unique customers** (`customer_unique_id`), yielding an **Average Order Value (AOV) of R\$ 159.83** and **Historical LTV of R\$ 165.17**.
* **Severe One-Time Buyer Concentration:** **`90,557` customers (`97.00%`)** placed exactly one delivered order, while only **`2,801` customers (`3.00%`)** returned for two or more orders (ranging from 2 to 15 orders).
* **Immediate Post-Acquisition Drop-Off:** Size-weighted retention falls sharply between Month 0 (`100.00%`) and Month 1 (`0.48%`) and Month 2 (`0.34%`), confirming that organic repeat purchasing is rare without structured post-delivery engagement.
* **Actionable Lifecycle Focus:** Converting even a small fraction of **Potential Loyalists** (recent first-time buyers) via a 15–30 day post-delivery cross-sell incentive offers higher ROI than broad discounts to **Hibernating / Lost** one-time buyers.

---

## Architecture & Tech Stack

| Layer | Tool | Purpose |
| :--- | :--- | :--- |
| **Data Inspection & Ingestion** | Python + PostgreSQL + DBeaver | Schema profiling (`inspect_csvs.py`), raw ingestion (`raw.*`), and analytical views (`analytics.*`) |
| **Cohort & RFM Modeling** | SQL (CTEs, Window Functions) | Calendar-month cohort indexing (`0–12`), retention rates, and tie-adjusted `NTILE(5)` RFM scoring |
| **Semantic Layer & BI** | Power BI Desktop + DAX | Star-schema model (`1:*` single-direction), custom `Date` table, cumulative cohort LTV, and 3-page report |

---

## Repository Structure

```text
olist-ecommerce-analytics/
├── Data/                              # Raw Olist CSV source files (excluded via .gitignore)
├── Sql/
│   ├── 01_create_schemas.sql          # Raw & analytics schema definitions
│   ├── 02_create_raw_tables.sql       # Raw landing table DDL definitions
│   ├── 02b_verify_raw_data.sql        # Raw CSV row-count verification checks
│   ├── 03_data_quality_checks.sql     # Orphan keys, duplicate checks & payment reconciliation
│   ├── 04_build_fact_orders.sql       # Order-grain & item-grain analytical fact views
│   ├── 05_cohort_retention.sql        # Cohort assignment (M0–M12) & retention matrix view
│   └── 06_rfm_segmentation.sql        # Fixed-snapshot RFM metrics, tie-adjusted scoring & segments
├── Powerbi/
│   └── Olist_Analytics.pbix           # 3-page Power BI report & DAX semantic model
├── Docs/
│   ├── methodology.md                 # Analytical rules, tie-handling & reconciliation log
│   └── data_dictionary.md             # Column-level definitions for all analytics views
├── Screenshots/
│   ├── 01_executive_overview.png      # Page 1: Executive Overview
│   ├── 02_cohort_retention.png        # Page 2: Cohort Retention Matrix & Curve
│   ├── 03_rfm_segmentation.png        # Page 3: RFM Segmentation & Action Scorecard
│   └── 04_data_model.png              # Power BI Star-Schema Model View
├── inspect_csvs.py                    # Initial CSV schema and row-count inspection script
├── .gitignore
└── README.md
```

---

## Dashboard Overview

### 1. Executive Overview
Tracks reconciled KPIs (Total Revenue, Total Orders, Total Customers, AOV, Historical LTV), monthly revenue/order trends (`2016-09` to `2018-08`), Top 10 product categories, Top 10 Brazilian states, and the Cumulative Cohort LTV curve across Months `0–12`.

![Executive Overview](Screenshots/01_executive_overview.png)

### 2. Cohort Retention (12-Month Matrix)
Displays acquisition cohorts (`YYYY-MM`) across calendar month offsets `0` to `12` using Size-Weighted Customer Retention %, keeping unobserved future months blank rather than coercing them to `0%`.

![Cohort Retention](Screenshots/02_cohort_retention.png)

### 3. RFM Segmentation
Breaks down all `93,358` customers across five actionable tiers (**Champions**, **Loyal Customers**, **Potential Loyalists**, **At Risk**, **Hibernating / Lost**), comparing customer headcount share against revenue share.

![RFM Segmentation](Screenshots/03_rfm_segmentation.png)

### 4. Star-Schema Data Model
Single-direction `1:*` relationships linking `Date`, `dim_customer_rfm`, `fact_orders`, `fact_order_items`, and `cohort_retention`.

![Star Schema Data Model](Screenshots/04_data_model.png)

---

## How to Reproduce

1. Create a PostgreSQL database named `olist_analytics` and execute the 7 scripts in `Sql/` (`01` through `06`) sequentially in DBeaver.
2. Open `Powerbi/Olist_Analytics.pbix` in Power BI Desktop, update the PostgreSQL data source credentials (Server: `localhost`, Database: `olist_analytics`), and click **Refresh**.
3. Review [Docs/methodology.md](Docs/methodology.md) and [Docs/data_dictionary.md](Docs/data_dictionary.md) for exact SQL and DAX definitions.

## Author
**Vansh** — [GitHub (@vanshh-1)](https://github.com/vanshh-1)

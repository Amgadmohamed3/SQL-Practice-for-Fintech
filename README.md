# 🏦 SQL Practice for Fintech — Advanced PostgreSQL Queries

## 📋 Project Overview

A collection of **15 advanced SQL scenarios** designed around fintech and financial KPI analysis, executed against the Northwind PostgreSQL database. Each query addresses a real-world business problem using window functions, CTEs, cohort analysis, and statistical segmentation.

**Tech Stack:** PostgreSQL, CTEs, Window Functions (NTILE, LAG, PERCENT_RANK, FIRST_VALUE)

---

## 📊 Scenarios Covered

| # | Scenario | Key SQL Techniques |
|---|----------|--------------------|
| 1 | **Cohort Analysis & Customer Retention** | `DATE_TRUNC`, monthly offset calculation, `FIRST_VALUE` window |
| 2 | **RFM Segmentation** | `NTILE(4)`, CASE-based tier assignment (Champions, At-Risk High-Value) |
| 3 | **ARPU & MoM Growth** | `LAG()` window, `COALESCE`, revenue-per-user calculation |
| 4 | **Cost of Discounting (Margin Erosion)** | Effective discount rate, gross-to-net revenue analysis |
| 5 | **Churn Rate & Lost Lifetime Value (LTV)** | 6-month inactivity threshold, `INTERVAL`, churned CLV summation |
| 6 | **Operational Cash Flow Bottlenecks** | Lead time calculation, `required_date` miss rate by shipper |
| 7 | **Pareto Principle (80/20 Rule)** | `PERCENT_RANK()`, top-20% revenue concentration |
| 8 | **Customer Re-activation (Win-Backs)** | Inter-order gap analysis, 365-day threshold detection |
| 9 | **Simulated Delinquency (DSO)** | Days Sales Outstanding by region, `COALESCE` for nulls |
| 10 | **Discount Dependency Test** | AOV comparison: discounted vs. zero-discount orders |
| 11 | **Repeat Purchase Rate (Short-Term Velocity)** | 30-day second-order rate, percentage of total base |
| 12 | **Sales Rep ROI (Revenue per Employee)** | Revenue, order count, and AOV per employee, ranked |
| 13 | **Cross-Sell & Market Basket Viability** | Self-join for co-purchased category pairs |
| 14 | **Working Capital Locked in Inventory** | `units_in_stock × unit_price` by supplier, top-3 |
| 15 | **Customer Concentration Risk** | Top-5% vs. bottom-50% revenue contribution comparison |

---

## 🔍 Query Highlights

### Cohort Retention Analysis (Scenario 1)
```sql
WITH activiation AS (
  SELECT customer_id, DATE_TRUNC('month', MIN(order_date))::date AS ac_month
  FROM orders GROUP BY 1
),
cohort AS (
  SELECT a.ac_month,
    (EXTRACT(year FROM o.order_date) - EXTRACT(year FROM a.ac_month))*12 +
     EXTRACT(month FROM o.order_date) - EXTRACT(month FROM a.ac_month) AS Moffset,
    o.customer_id
  FROM activiation a LEFT JOIN orders o ON a.customer_id = o.customer_id
)
SELECT ac_month, Moffset, retention,
  ROUND((retention::numeric / FIRST_VALUE(retention) OVER(PARTITION BY ac_month ORDER BY ac_month))*100, 2)
FROM (SELECT ac_month, Moffset, COUNT(customer_id) AS retention FROM cohort GROUP BY 1,2) retain
WHERE Moffset < 4;
```

### RFM Segmentation (Scenario 2)
```sql
WITH rfm_segmentation AS (
  SELECT *, NTILE(4) OVER (ORDER BY Monetary) AS Mone_tile,
            NTILE(4) OVER (ORDER BY Frequency) AS Freq_tile,
            NTILE(4) OVER (ORDER BY Recency DESC) AS Recen_tile
  FROM rfm
)
SELECT customer_id, recency, Frequency, Monetary,
  CASE WHEN Mone_tile=4 AND Freq_tile=4 AND Recen_tile=4 THEN 'Champions'
       WHEN Mone_tile=4 AND Recen_tile=1 THEN 'At-Risk High-Value'
       ELSE 'Average' END AS Tier
FROM rfm_segmentation;
```

---

## 🎓 Skills Demonstrated

| Category | Details |
|----------|---------|
| **Window Functions** | `NTILE`, `LAG`, `FIRST_VALUE`, `PERCENT_RANK`, `ROW_NUMBER` |
| **CTEs** | Multi-level CTEs with 3+ nesting levels for complex transformations |
| **Aggregation** | `GROUP BY` with `HAVING`, conditional aggregation via `CASE` |
| **Date Arithmetic** | `DATE_TRUNC`, `EXTRACT`, `INTERVAL`, month-offset calculations |
| **Business Analytics** | RFM, cohort retention, churn, Pareto, DSO, market basket analysis |

---

## 📂 Project Structure

```
SQL Practice For Fintech/
├── Practice Queries.sql    # All 15 scenarios with inline documentation
└── README.md
```

---

## 👤 Author

**Amgad Mohamed Abdelghfar**  
📧 amgadabdelghfar3@gmail.com  
🔗 [LinkedIn](https://www.linkedin.com/in/amgadabdelghfar/)

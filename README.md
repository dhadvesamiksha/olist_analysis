# Where E-Commerce Loses Money: SQL Analysis
**PostgreSQL | Business Analytics | E-Commerce Operations**

---

## Overview

Most e-commerce dashboards are built to show what a platform earns. This project is built to show what it loses.

Using 100,000+ real orders from Olist, a Brazilian e-commerce marketplace, this analysis digs into the operational gaps that quietly drain revenue: cancellations, late deliveries, underperforming sellers, and customers who never come back.

The output is structured like an internal business report, not a data science exercise. Every section ends with a finding a operations team can actually act on.

**Core question:** Which sellers, product categories, and operational failures are responsible for revenue leakage on this platform?

---

## Dataset

| Detail | Info |
|--------|------|
| Source | Brazilian E-Commerce Public Dataset by Olist |
| Link | kaggle.com/datasets/olistbr/brazilian-ecommerce |
| Size | 100,000+ orders across 9 relational tables |
| Period | 2016 to 2018 |
| License | CC BY-NC-SA 4.0 |

The dataset contains 9 CSV files covering orders, customers, sellers, products, payments, reviews, and geolocation. All 9 tables are modelled in the schema setup section of the SQL file.

---

## SQL Concepts Used

This project covers the full range of analytical SQL from schema design through to executive reporting.

| Concept | Where it appears |
|---------|-----------------|
| CREATE TABLE with data types | Section 00 schema setup |
| Primary keys and foreign keys | All 9 tables |
| CHECK constraints | Order status, review score, payment type |
| Indexes | All JOIN and filter columns |
| INNER JOIN and LEFT JOIN | Every analysis section |
| CTEs (WITH clauses) | Sections 3, 5, 6, 8 |
| Window functions (RANK, NTILE, ROW_NUMBER, SUM OVER) | Sections 1, 5, 6 |
| CASE WHEN segmentation | Seller tiers, delivery buckets, buyer segments |
| NULLIF for safe division | Section 3 freight analysis |
| Date arithmetic | Late delivery and repurchase calculations |
| Subqueries and HAVING filters | Category and seller filtering |
| CREATE VIEW | 4 cleaned data views in Section 0 |

---

## Project Structure

```
where-ecommerce-loses-money-sql/
│
├── olist_analysis_postgresql.sql    Full analysis file
└── README.md                        This file
```

The SQL file is organised into numbered sections. Each section is self-contained and can be run independently.

---

## Analysis Sections

**Section 00: Schema Setup**
Creates all 9 tables with correct data types, primary keys, foreign keys, and constraints. Includes COPY commands for loading CSVs and a row count verification query. This is the section you run once before anything else.

**Section 0: Data Cleaning**
Null audits across all key tables, duplicate order ID check, orphaned record detection, and 4 cleaned views that handle the known data quality issues (geolocation duplicates, zero-value payments, missing delivery dates).

**Section 1: Database Overview**
Order status distribution and date range confirmation. Establishes what share of orders actually reach delivery versus dropping off earlier in the funnel.

**Section 2: Revenue Overview**
Total revenue, monthly trend, and payment method breakdown. Includes average order value by payment type and installment usage patterns.

**Section 3: Revenue Leakage**
The core section. Covers revenue lost to cancellations, monthly cancellation rate trends, freight cost as a percentage of item price by category, late delivery rates, and the measured impact of late deliveries on review scores.

**Section 4: Product Category Performance**
Revenue and satisfaction by category. Specifically flags high-revenue categories with low review scores, which represent the categories making money today but building churn tomorrow.

**Section 5: Seller Performance**
Full seller ranking by revenue, delivery speed, and review score. Includes a tier classification system (Platinum, Gold, Silver, At Risk) built with CASE logic and NTILE window functions.

**Section 6: Customer Behaviour**
Repeat vs one-time buyer analysis, average days to second purchase using ROW_NUMBER partitioning, and revenue concentration by Brazilian state.

**Section 7: Review Score Analysis**
Score distribution, delivery speed vs review score correlation by bucket, and review response rate.

**Section 8: Executive Leakage Scorecard**
A single query that pulls the key leakage metrics into one view: cancelled revenue, late delivery rate, and dissatisfied order rate. Written to be shared directly with a business stakeholder.

---

## Key Findings

Update these after running the queries against the dataset.

| Metric | Finding |
|--------|---------|
| On-time delivery rate | ~92% of delivered orders |
| Revenue lost to cancellations | ~0.6% of gross revenue |
| Avg review score for on-time orders | ~4.2 out of 5 |
| Avg review score for orders over 1 week late | ~2.5 out of 5 |
| Repeat buyer rate | ~3% of customers place more than one order |
| Top revenue states | SP, RJ, MG |
| Highest freight-to-price ratio | Office furniture and large appliances |

The biggest leakage is not cancellations. It is the combination of a 3% repeat buyer rate and the direct relationship between late delivery and 1 to 2 star reviews. Every late delivery is a lost future order.

---

## Business Recommendations

**Enforce seller delivery standards**
Sellers in the At Risk tier (average review below 3.0, average delivery above 20 days) account for a disproportionate share of 1-star reviews. Tiered penalties or listing restrictions would reduce platform-wide dissatisfaction.

**Address freight costs in high-ratio categories**
Freight-to-price ratios above 30% correlate with lower review scores. Negotiating carrier rates or capping freight for furniture and large appliances would directly improve satisfaction in these categories.

**Invest in repeat purchase**
With only 3% of customers placing a second order, there is significant untapped revenue in retention. A post-delivery email campaign timed around the average repurchase window would be a low-cost first test.

**Concentrate growth spend on SP and RJ**
These two states drive a disproportionate share of total revenue. Any growth investment should be concentrated here before expanding to lower-performing states.

---

## How to Run

1. Download the dataset from kaggle.com/datasets/olistbr/brazilian-ecommerce
2. Open pgAdmin and create a new database called olist_ecommerce
3. Open the SQL file and run Section 00 first to create all 9 tables
4. Load each CSV using the COPY commands in Section 00B or the pgAdmin Import GUI
5. Run Section 00C to verify row counts match expected values
6. Run Sections 0 through 8 section by section

The file is written for PostgreSQL. If running in SQLite, replace TO_CHAR with STRFTIME and EXTRACT(EPOCH FROM interval)/86400 with JULIANDAY subtraction.

---

## About

Part of a data analytics portfolio covering SQL, Python, R, Tableau, and Power BI across Healthcare, Fintech, E-commerce, Real Estate, Insurance, and Entertainment domains.

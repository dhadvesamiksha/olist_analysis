-- ============================================================
-- SECTION 00: DATABASE SCHEMA SETUP
-- Run this ONCE before loading any data.
-- Creates all 9 tables with correct data types,
-- primary keys, foreign keys, and constraints.
-- ============================================================
-- HOW TO USE:
--   1. Run this entire section first in pgAdmin
--   2. Load each CSV using the COPY commands in Section 00B
--   3. Then run Sections 0 through 8 for analysis
-- ============================================================


-- Drop tables if they already exist (safe re-run)
-- Order matters — drop child tables before parent tables
DROP TABLE IF EXISTS olist_order_reviews_dataset      CASCADE;
DROP TABLE IF EXISTS olist_order_payments_dataset     CASCADE;
DROP TABLE IF EXISTS olist_order_items_dataset        CASCADE;
DROP TABLE IF EXISTS olist_orders_dataset             CASCADE;
DROP TABLE IF EXISTS olist_customers_dataset          CASCADE;
DROP TABLE IF EXISTS olist_sellers_dataset            CASCADE;
DROP TABLE IF EXISTS olist_products_dataset           CASCADE;
DROP TABLE IF EXISTS olist_geolocation_dataset        CASCADE;
DROP TABLE IF EXISTS product_category_name_translation CASCADE;


-- ============================================================
-- TABLE 1: Customers
-- One row per unique customer visit (customer_id is per order,
-- customer_unique_id is the true unique customer identifier)
-- ============================================================
CREATE TABLE olist_customers_dataset (
    customer_id             VARCHAR(50)  NOT NULL,
    customer_unique_id      VARCHAR(50)  NOT NULL,
    customer_zip_code_prefix INTEGER,
    customer_city           VARCHAR(100),
    customer_state          CHAR(2),
    CONSTRAINT pk_customers PRIMARY KEY (customer_id)
);

COMMENT ON TABLE olist_customers_dataset IS
    'Customer location data. customer_id is order-specific; customer_unique_id identifies the real person.';
COMMENT ON COLUMN olist_customers_dataset.customer_unique_id IS
    'Use this column to identify repeat buyers — customer_id changes per order.';


-- ============================================================
-- TABLE 2: Sellers
-- ============================================================
CREATE TABLE olist_sellers_dataset (
    seller_id               VARCHAR(50)  NOT NULL,
    seller_zip_code_prefix  INTEGER,
    seller_city             VARCHAR(100),
    seller_state            CHAR(2),
    CONSTRAINT pk_sellers PRIMARY KEY (seller_id)
);

COMMENT ON TABLE olist_sellers_dataset IS
    'Seller location data. One row per seller.';


-- ============================================================
-- TABLE 3: Product Category Name Translation
-- Maps Portuguese category names to English
-- ============================================================
CREATE TABLE product_category_name_translation (
    product_category_name         VARCHAR(100) NOT NULL,
    product_category_name_english VARCHAR(100),
    CONSTRAINT pk_category_translation PRIMARY KEY (product_category_name)
);

COMMENT ON TABLE product_category_name_translation IS
    'Lookup table mapping Portuguese product category names to English equivalents.';


-- ============================================================
-- TABLE 4: Products
-- ============================================================
CREATE TABLE olist_products_dataset (
    product_id                   VARCHAR(50)    NOT NULL,
    product_category_name        VARCHAR(100),
    product_name_lenght          INTEGER,
    product_description_lenght   INTEGER,
    product_photos_qty           INTEGER,
    product_weight_g             NUMERIC(10, 2),
    product_length_cm            NUMERIC(10, 2),
    product_height_cm            NUMERIC(10, 2),
    product_width_cm             NUMERIC(10, 2),
    CONSTRAINT pk_products PRIMARY KEY (product_id),
    CONSTRAINT fk_products_category
        FOREIGN KEY (product_category_name)
        REFERENCES product_category_name_translation (product_category_name)
        ON DELETE SET NULL
);

COMMENT ON TABLE olist_products_dataset IS
    'Product catalogue with dimensions and category. Note: product_name_lenght is a typo in the original dataset — kept as-is to match CSV column name.';
COMMENT ON COLUMN olist_products_dataset.product_category_name IS
    'Portuguese category name — JOIN to product_category_name_translation for English.';


-- ============================================================
-- TABLE 5: Geolocation
-- Multiple rows per zip code prefix (known data quality issue)
-- Use vw_clean_geolocation view for analysis to avoid row multiplication
-- ============================================================
CREATE TABLE olist_geolocation_dataset (
    geolocation_zip_code_prefix INTEGER,
    geolocation_lat             NUMERIC(18, 15),
    geolocation_lng             NUMERIC(18, 15),
    geolocation_city            VARCHAR(100),
    geolocation_state           CHAR(2)
);
-- No PRIMARY KEY — this table intentionally has duplicate zip codes
-- Always use vw_clean_geolocation when joining to other tables

CREATE INDEX idx_geolocation_zip
    ON olist_geolocation_dataset (geolocation_zip_code_prefix);

COMMENT ON TABLE olist_geolocation_dataset IS
    'Zip code to lat/lng mapping. Contains duplicate zip codes — never JOIN directly to orders. Use vw_clean_geolocation view instead.';


-- ============================================================
-- TABLE 6: Orders
-- Central fact table — connects customers to all other tables
-- ============================================================
CREATE TABLE olist_orders_dataset (
    order_id                        VARCHAR(50)  NOT NULL,
    customer_id                     VARCHAR(50)  NOT NULL,
    order_status                    VARCHAR(20)  NOT NULL,
    order_purchase_timestamp        TIMESTAMP,
    order_approved_at               TIMESTAMP,
    order_delivered_carrier_date    TIMESTAMP,
    order_delivered_customer_date   TIMESTAMP,
    order_estimated_delivery_date   TIMESTAMP,
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id)
        REFERENCES olist_customers_dataset (customer_id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_order_status CHECK (
        order_status IN (
            'delivered','shipped','canceled','processing',
            'approved','invoiced','created','unavailable'
        )
    )
);

CREATE INDEX idx_orders_customer_id  ON olist_orders_dataset (customer_id);
CREATE INDEX idx_orders_status       ON olist_orders_dataset (order_status);
CREATE INDEX idx_orders_purchase_ts  ON olist_orders_dataset (order_purchase_timestamp);

COMMENT ON TABLE olist_orders_dataset IS
    'Central fact table. Every order has exactly one customer. Use order_id to join to items, payments, and reviews.';
COMMENT ON COLUMN olist_orders_dataset.order_status IS
    'Possible values: delivered, shipped, canceled, processing, approved, invoiced, created, unavailable.';


-- ============================================================
-- TABLE 7: Order Items
-- One row per item per order (orders with 2 items have 2 rows)
-- ============================================================
CREATE TABLE olist_order_items_dataset (
    order_id             VARCHAR(50)    NOT NULL,
    order_item_id        INTEGER        NOT NULL,
    product_id           VARCHAR(50)    NOT NULL,
    seller_id            VARCHAR(50)    NOT NULL,
    shipping_limit_date  TIMESTAMP,
    price                NUMERIC(10, 2) NOT NULL,
    freight_value        NUMERIC(10, 2) NOT NULL DEFAULT 0,
    CONSTRAINT pk_order_items PRIMARY KEY (order_id, order_item_id),
    CONSTRAINT fk_items_order
        FOREIGN KEY (order_id)
        REFERENCES olist_orders_dataset (order_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_items_product
        FOREIGN KEY (product_id)
        REFERENCES olist_products_dataset (product_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_items_seller
        FOREIGN KEY (seller_id)
        REFERENCES olist_sellers_dataset (seller_id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_price_positive       CHECK (price >= 0),
    CONSTRAINT chk_freight_non_negative CHECK (freight_value >= 0)
);

CREATE INDEX idx_items_order_id   ON olist_order_items_dataset (order_id);
CREATE INDEX idx_items_product_id ON olist_order_items_dataset (product_id);
CREATE INDEX idx_items_seller_id  ON olist_order_items_dataset (seller_id);

COMMENT ON TABLE olist_order_items_dataset IS
    'One row per item per order. A single order_id can appear multiple times if the order contains multiple items. Use (order_id, order_item_id) as composite primary key.';


-- ============================================================
-- TABLE 8: Order Payments
-- One row per payment method per order
-- (orders paid with multiple methods have multiple rows)
-- ============================================================
CREATE TABLE olist_order_payments_dataset (
    order_id              VARCHAR(50)    NOT NULL,
    payment_sequential    INTEGER        NOT NULL,
    payment_type          VARCHAR(20)    NOT NULL,
    payment_installments  INTEGER        NOT NULL DEFAULT 1,
    payment_value         NUMERIC(10, 2) NOT NULL,
    CONSTRAINT pk_order_payments PRIMARY KEY (order_id, payment_sequential),
    CONSTRAINT fk_payments_order
        FOREIGN KEY (order_id)
        REFERENCES olist_orders_dataset (order_id)
        ON DELETE CASCADE,
    CONSTRAINT chk_payment_type CHECK (
        payment_type IN ('credit_card','boleto','voucher','debit_card','not_defined')
    ),
    CONSTRAINT chk_payment_value_non_negative CHECK (payment_value >= 0),
    CONSTRAINT chk_installments_positive      CHECK (payment_installments >= 1)
);

CREATE INDEX idx_payments_order_id ON olist_order_payments_dataset (order_id);

COMMENT ON TABLE olist_order_payments_dataset IS
    'Payment records per order. One order can have multiple payment rows if paid with multiple methods. Always SUM payment_value per order_id to get total order value.';
COMMENT ON COLUMN olist_order_payments_dataset.payment_sequential IS
    'Sequence number when multiple payment methods are used for one order.';


-- ============================================================
-- TABLE 9: Order Reviews
-- ============================================================
CREATE TABLE olist_order_reviews_dataset (
    review_id               VARCHAR(50)  NOT NULL,
    order_id                VARCHAR(50)  NOT NULL,
    review_score            INTEGER,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    CONSTRAINT pk_reviews PRIMARY KEY (review_id),
    CONSTRAINT fk_reviews_order
        FOREIGN KEY (order_id)
        REFERENCES olist_orders_dataset (order_id)
        ON DELETE CASCADE,
    CONSTRAINT chk_review_score CHECK (
        review_score BETWEEN 1 AND 5 OR review_score IS NULL
    )
);

CREATE INDEX idx_reviews_order_id    ON olist_order_reviews_dataset (order_id);
CREATE INDEX idx_reviews_score       ON olist_order_reviews_dataset (review_score);

COMMENT ON TABLE olist_order_reviews_dataset IS
    'Customer reviews per order. review_score ranges from 1 (worst) to 5 (best). Some orders have no review — use LEFT JOIN when joining to orders.';


-- ============================================================
-- SECTION 00B: LOAD DATA FROM CSV FILES
-- Run after creating tables above.
-- Replace the file paths with your actual local paths.
-- ============================================================

-- Load order of CSV files matters — parent tables before child tables

COPY product_category_name_translation
FROM 'C:/olist_data/product_category_name_translation.csv'
DELIMITER ',' CSV HEADER;

COPY olist_customers_dataset
FROM 'C:/olist_data/olist_customers_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_sellers_dataset
FROM 'C:/olist_data/olist_sellers_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_products_dataset
FROM 'C:/olist_data/olist_products_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_geolocation_dataset
FROM 'C:/olist_data/olist_geolocation_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_orders_dataset
FROM 'C:/olist_data/olist_orders_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_order_items_dataset
FROM 'C:/olist_data/olist_order_items_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_order_payments_dataset
FROM 'C:/olist_data/olist_order_payments_dataset.csv'
DELIMITER ',' CSV HEADER;

COPY olist_order_reviews_dataset
FROM 'C:/olist_data/olist_order_reviews_dataset.csv'
DELIMITER ',' CSV HEADER;
-- Note: On Mac/Linux replace C:/olist_data/ with /Users/yourname/olist_data/
-- Note: If COPY fails due to permissions use pgAdmin Import/Export GUI instead


-- ============================================================
-- SECTION 00C: VERIFY DATA LOADED CORRECTLY
-- Run after loading all CSVs to confirm row counts
-- ============================================================
SELECT
    'olist_customers_dataset'          AS table_name,
    COUNT(*)                           AS row_count
FROM olist_customers_dataset
UNION ALL
SELECT 'olist_sellers_dataset',        COUNT(*) FROM olist_sellers_dataset
UNION ALL
SELECT 'olist_products_dataset',       COUNT(*) FROM olist_products_dataset
UNION ALL
SELECT 'olist_geolocation_dataset',    COUNT(*) FROM olist_geolocation_dataset
UNION ALL
SELECT 'olist_orders_dataset',         COUNT(*) FROM olist_orders_dataset
UNION ALL
SELECT 'olist_order_items_dataset',    COUNT(*) FROM olist_order_items_dataset
UNION ALL
SELECT 'olist_order_payments_dataset', COUNT(*) FROM olist_order_payments_dataset
UNION ALL
SELECT 'olist_order_reviews_dataset',  COUNT(*) FROM olist_order_reviews_dataset
UNION ALL
SELECT 'product_category_name_translation', COUNT(*) FROM product_category_name_translation
ORDER BY table_name;

-- Expected row counts (approximate):
-- olist_customers_dataset:           99,441
-- olist_sellers_dataset:              3,095
-- olist_products_dataset:            32,951
-- olist_geolocation_dataset:       1,000,163
-- olist_orders_dataset:             99,441
-- olist_order_items_dataset:        112,650
-- olist_order_payments_dataset:     103,886
-- olist_order_reviews_dataset:       99,224
-- product_category_name_translation:     71
-- ============================================================
-- OLIST E-COMMERCE: REVENUE LEAKAGE & FUNNEL ANALYSIS
-- Dataset: Brazilian E-Commerce Public Dataset by Olist (Kaggle)
-- Author: [Your Name]
-- Tool: PostgreSQL
-- ============================================================
-- TABLES USED:
--   olist_orders_dataset
--   olist_order_items_dataset
--   olist_order_payments_dataset
--   olist_order_reviews_dataset
--   olist_customers_dataset
--   olist_sellers_dataset
--   olist_products_dataset
--   olist_geolocation_dataset
--   product_category_name_translation
-- ============================================================


-- ============================================================
-- SECTION 0: DATA CLEANING & PREPARATION
-- Run this section first before any analysis.
-- Creates cleaned views so all downstream queries are safe.
-- ============================================================

-- 0.1 Inspect raw null counts across all key tables

-- Orders table nulls
SELECT
    COUNT(*)                                                           AS total_rows,
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END)                 AS null_order_id,
    SUM(CASE WHEN customer_id IS NULL THEN 1 ELSE 0 END)              AS null_customer_id,
    SUM(CASE WHEN order_status IS NULL THEN 1 ELSE 0 END)             AS null_status,
    SUM(CASE WHEN order_purchase_timestamp IS NULL THEN 1 ELSE 0 END) AS null_purchase_ts,
    SUM(CASE WHEN order_approved_at IS NULL THEN 1 ELSE 0 END)        AS null_approved_at,
    SUM(CASE WHEN order_delivered_customer_date IS NULL THEN 1 ELSE 0 END) AS null_delivered_date,
    SUM(CASE WHEN order_estimated_delivery_date IS NULL THEN 1 ELSE 0 END) AS null_estimated_date
FROM olist_orders_dataset;

-- Payments table nulls
SELECT
    COUNT(*)                                                      AS total_rows,
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END)            AS null_order_id,
    SUM(CASE WHEN payment_value IS NULL THEN 1 ELSE 0 END)       AS null_payment_value,
    SUM(CASE WHEN payment_type IS NULL THEN 1 ELSE 0 END)        AS null_payment_type,
    SUM(CASE WHEN payment_value = 0 THEN 1 ELSE 0 END)           AS zero_payment_value
FROM olist_order_payments_dataset;

-- Products table nulls
SELECT
    COUNT(*)                                                           AS total_rows,
    SUM(CASE WHEN product_id IS NULL THEN 1 ELSE 0 END)               AS null_product_id,
    SUM(CASE WHEN product_category_name IS NULL THEN 1 ELSE 0 END)    AS null_category
FROM olist_products_dataset;

-- Reviews table nulls
SELECT
    COUNT(*)                                                              AS total_rows,
    SUM(CASE WHEN review_score IS NULL THEN 1 ELSE 0 END)                AS null_review_score,
    SUM(CASE WHEN review_answer_timestamp IS NULL THEN 1 ELSE 0 END)     AS null_answer_ts
FROM olist_order_reviews_dataset;


-- 0.2 Check for duplicate order IDs
SELECT
    order_id,
    COUNT(*) AS occurrences
FROM olist_orders_dataset
GROUP BY order_id
HAVING COUNT(*) > 1;
-- Expected: 0 rows


-- 0.3 Check for duplicate rows in geolocation (known issue)
SELECT
    geolocation_zip_code_prefix,
    COUNT(*) AS row_count
FROM olist_geolocation_dataset
GROUP BY geolocation_zip_code_prefix
HAVING COUNT(*) > 1
LIMIT 10;


-- 0.4 Orders where review timestamp is BEFORE purchase timestamp
SELECT COUNT(*) AS suspicious_review_timestamps
FROM olist_orders_dataset o
JOIN olist_order_reviews_dataset r ON o.order_id = r.order_id
WHERE r.review_creation_date < o.order_purchase_timestamp;


-- 0.5 Orders with no matching payment record (orphaned orders)
SELECT COUNT(*) AS orders_missing_payment
FROM olist_orders_dataset o
LEFT JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE p.order_id IS NULL;


-- 0.6 Create a CLEANED ORDERS VIEW
CREATE OR REPLACE VIEW vw_clean_orders AS
SELECT
    o.order_id,
    o.customer_id,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_approved_at,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date
FROM olist_orders_dataset o
WHERE
    o.order_purchase_timestamp IS NOT NULL
    AND NOT (o.order_status = 'delivered' AND o.order_delivered_customer_date IS NULL)
    AND NOT (
        o.order_delivered_customer_date IS NOT NULL
        AND o.order_delivered_customer_date < o.order_purchase_timestamp
    );


-- 0.7 Create a CLEANED PAYMENTS VIEW
CREATE OR REPLACE VIEW vw_clean_payments AS
SELECT
    order_id,
    SUM(payment_value)         AS payment_value,
    MAX(payment_type)          AS payment_type,
    SUM(payment_installments)  AS payment_installments
FROM olist_order_payments_dataset
WHERE payment_value > 0
GROUP BY order_id;


-- 0.8 Create a CLEANED PRODUCTS VIEW
CREATE OR REPLACE VIEW vw_clean_products AS
SELECT
    pr.product_id,
    COALESCE(t.product_category_name_english, 'Uncategorized') AS category_english,
    pr.product_weight_g,
    pr.product_length_cm,
    pr.product_height_cm,
    pr.product_width_cm
FROM olist_products_dataset pr
LEFT JOIN product_category_name_translation t
    ON pr.product_category_name = t.product_category_name;


-- 0.9 Create a DEDUPLICATED GEOLOCATION VIEW
CREATE OR REPLACE VIEW vw_clean_geolocation AS
SELECT
    geolocation_zip_code_prefix,
    AVG(geolocation_lat)   AS geolocation_lat,
    AVG(geolocation_lng)   AS geolocation_lng,
    MAX(geolocation_city)  AS geolocation_city,
    MAX(geolocation_state) AS geolocation_state
FROM olist_geolocation_dataset
GROUP BY geolocation_zip_code_prefix;


-- 0.10 Verify cleaned views — row count comparison
SELECT 'raw_orders'     AS source, COUNT(*) AS rows FROM olist_orders_dataset
UNION ALL
SELECT 'clean_orders'   AS source, COUNT(*) AS rows FROM vw_clean_orders
UNION ALL
SELECT 'raw_payments'   AS source, COUNT(*) AS rows FROM olist_order_payments_dataset
UNION ALL
SELECT 'clean_payments' AS source, COUNT(*) AS rows FROM vw_clean_payments;


-- ============================================================
-- SECTION 1: DATABASE OVERVIEW & DATA QUALITY CHECKS
-- ============================================================

-- 1.1 Total orders by status
SELECT
    order_status,
    COUNT(order_id)                                                       AS total_orders,
    ROUND(COUNT(order_id) * 100.0 / SUM(COUNT(order_id)) OVER (), 2)    AS pct_of_total
FROM olist_orders_dataset
GROUP BY order_status
ORDER BY total_orders DESC;


-- 1.2 Date range of the dataset
SELECT
    MIN(order_purchase_timestamp) AS earliest_order,
    MAX(order_purchase_timestamp) AS latest_order,
    COUNT(DISTINCT order_id)      AS total_orders
FROM olist_orders_dataset;


-- 1.3 Null/missing value audit on key columns
SELECT
    COUNT(*)                                                         AS total_orders,
    COUNT(*) - COUNT(order_approved_at)                             AS missing_approval_date,
    COUNT(*) - COUNT(order_delivered_customer_date)                 AS missing_delivery_date,
    COUNT(*) - COUNT(order_estimated_delivery_date)                 AS missing_estimated_date
FROM olist_orders_dataset;


-- ============================================================
-- SECTION 2: REVENUE OVERVIEW
-- ============================================================

-- 2.1 Total revenue, avg order value, and order count
SELECT
    COUNT(DISTINCT o.order_id)     AS total_orders,
    ROUND(SUM(p.payment_value), 2) AS total_revenue,
    ROUND(AVG(p.payment_value), 2) AS avg_order_value,
    ROUND(MIN(p.payment_value), 2) AS min_order_value,
    ROUND(MAX(p.payment_value), 2) AS max_order_value
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered';


-- 2.2 Monthly revenue trend
-- PostgreSQL: TO_CHAR replaces SQLite's STRFTIME
SELECT
    TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM') AS order_month,
    COUNT(DISTINCT o.order_id)                      AS orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)         AS monthly_revenue,
    ROUND(AVG(p.payment_value)::NUMERIC, 2)         AS avg_order_value
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
GROUP BY order_month
ORDER BY order_month;


-- 2.3 Revenue by payment type
SELECT
    p.payment_type,
    COUNT(DISTINCT o.order_id)            AS orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)  AS total_revenue,
    ROUND(AVG(p.payment_value)::NUMERIC, 2)  AS avg_order_value,
    ROUND(AVG(p.payment_installments)::NUMERIC, 1) AS avg_installments
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
GROUP BY p.payment_type
ORDER BY total_revenue DESC;


-- ============================================================
-- SECTION 3: REVENUE LEAKAGE ANALYSIS
-- ============================================================

-- 3.1 Revenue lost to cancelled and non-delivered orders
SELECT
    o.order_status,
    COUNT(DISTINCT o.order_id)            AS orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2) AS lost_revenue
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status NOT IN (
    'delivered','shipped','processing','approved','created','invoiced'
)
GROUP BY o.order_status
ORDER BY lost_revenue DESC;


-- 3.2 Cancellation rate by month
WITH monthly_orders AS (
    SELECT
        TO_CHAR(order_purchase_timestamp, 'YYYY-MM')          AS order_month,
        COUNT(order_id)                                        AS total_orders,
        SUM(CASE WHEN order_status = 'canceled' THEN 1 ELSE 0 END) AS cancelled_orders
    FROM olist_orders_dataset
    GROUP BY order_month
)
SELECT
    order_month,
    total_orders,
    cancelled_orders,
    ROUND(cancelled_orders * 100.0 / total_orders, 2) AS cancellation_rate_pct
FROM monthly_orders
ORDER BY order_month;


-- 3.3 Freight cost as % of order value by category
-- PostgreSQL: NULLIF works the same as SQLite
SELECT
    t.product_category_name_english                                    AS category,
    COUNT(DISTINCT i.order_id)                                         AS orders,
    ROUND(AVG(i.price)::NUMERIC, 2)                                    AS avg_item_price,
    ROUND(AVG(i.freight_value)::NUMERIC, 2)                            AS avg_freight,
    ROUND((AVG(i.freight_value / NULLIF(i.price, 0)) * 100)::NUMERIC, 1) AS freight_to_price_pct
FROM olist_order_items_dataset i
JOIN olist_products_dataset pr      ON i.product_id = pr.product_id
JOIN product_category_name_translation t ON pr.product_category_name = t.product_category_name
JOIN olist_orders_dataset o         ON i.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY category
HAVING COUNT(DISTINCT i.order_id) > 100
ORDER BY freight_to_price_pct DESC
LIMIT 20;


-- 3.4 Late deliveries
-- PostgreSQL: EXTRACT(EPOCH FROM ...) / 86400 replaces JULIANDAY
SELECT
    COUNT(order_id)                                                AS total_delivered,
    SUM(CASE WHEN order_delivered_customer_date > order_estimated_delivery_date
             THEN 1 ELSE 0 END)                                    AS late_deliveries,
    ROUND(
        SUM(CASE WHEN order_delivered_customer_date > order_estimated_delivery_date
                 THEN 1 ELSE 0 END) * 100.0 / COUNT(order_id), 2
    )                                                              AS late_delivery_pct,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (
            order_delivered_customer_date - order_estimated_delivery_date
        )) / 86400
    )::NUMERIC, 1)                                                 AS avg_days_late_or_early
FROM olist_orders_dataset
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL;


-- 3.5 Late delivery impact on review scores
SELECT
    CASE
        WHEN order_delivered_customer_date <= order_estimated_delivery_date
            THEN 'On Time'
        WHEN EXTRACT(EPOCH FROM (order_delivered_customer_date - order_estimated_delivery_date))
             / 86400 <= 3
            THEN '1-3 Days Late'
        WHEN EXTRACT(EPOCH FROM (order_delivered_customer_date - order_estimated_delivery_date))
             / 86400 <= 7
            THEN '4-7 Days Late'
        ELSE 'Over 1 Week Late'
    END                                                            AS delivery_status,
    COUNT(o.order_id)                                              AS orders,
    ROUND(AVG(r.review_score)::NUMERIC, 2)                         AS avg_review_score,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)                        AS total_revenue
FROM olist_orders_dataset o
JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_status
ORDER BY avg_review_score DESC;


-- ============================================================
-- SECTION 4: PRODUCT CATEGORY PERFORMANCE
-- ============================================================

-- 4.1 Revenue, volume, and avg review by category
SELECT
    t.product_category_name_english                                    AS category,
    COUNT(DISTINCT o.order_id)                                         AS total_orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)                            AS total_revenue,
    ROUND(AVG(p.payment_value)::NUMERIC, 2)                            AS avg_order_value,
    ROUND(AVG(r.review_score)::NUMERIC, 2)                             AS avg_review_score,
    ROUND((SUM(p.payment_value) * 100.0 /
           SUM(SUM(p.payment_value)) OVER ())::NUMERIC, 2)             AS revenue_share_pct
FROM olist_orders_dataset o
JOIN olist_order_items_dataset i    ON o.order_id = i.order_id
JOIN olist_products_dataset pr      ON i.product_id = pr.product_id
JOIN product_category_name_translation t ON pr.product_category_name = t.product_category_name
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
GROUP BY category
HAVING COUNT(DISTINCT o.order_id) > 50
ORDER BY total_revenue DESC
LIMIT 20;


-- 4.2 High revenue but low satisfaction categories
SELECT
    t.product_category_name_english                AS category,
    COUNT(DISTINCT o.order_id)                     AS orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)        AS total_revenue,
    ROUND(AVG(r.review_score)::NUMERIC, 2)         AS avg_review_score,
    ROUND(AVG(i.freight_value)::NUMERIC, 2)        AS avg_freight
FROM olist_orders_dataset o
JOIN olist_order_items_dataset i    ON o.order_id = i.order_id
JOIN olist_products_dataset pr      ON i.product_id = pr.product_id
JOIN product_category_name_translation t ON pr.product_category_name = t.product_category_name
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
GROUP BY category
HAVING COUNT(DISTINCT o.order_id) > 100
   AND AVG(r.review_score) < 3.5
ORDER BY total_revenue DESC;


-- ============================================================
-- SECTION 5: SELLER PERFORMANCE ANALYSIS
-- ============================================================

-- 5.1 Seller ranking by revenue with delivery and review metrics
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT o.order_id)                                   AS orders_fulfilled,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)                      AS total_revenue,
    ROUND(AVG(r.review_score)::NUMERIC, 2)                       AS avg_review_score,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400
    )::NUMERIC, 1)                                               AS avg_delivery_days,
    SUM(CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date
             THEN 1 ELSE 0 END)                                  AS late_deliveries
FROM olist_sellers_dataset s
JOIN olist_order_items_dataset i    ON s.seller_id = i.seller_id
JOIN olist_orders_dataset o         ON i.order_id = o.order_id
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_id, s.seller_city, s.seller_state
HAVING COUNT(DISTINCT o.order_id) >= 10
ORDER BY total_revenue DESC
LIMIT 30;


-- 5.2 Underperforming sellers
WITH seller_metrics AS (
    SELECT
        s.seller_id,
        s.seller_state,
        COUNT(DISTINCT o.order_id)                               AS orders,
        ROUND(AVG(r.review_score)::NUMERIC, 2)                   AS avg_review,
        ROUND(SUM(p.payment_value)::NUMERIC, 2)                  AS revenue,
        ROUND(AVG(
            EXTRACT(EPOCH FROM (
                o.order_delivered_customer_date - o.order_estimated_delivery_date
            )) / 86400
        )::NUMERIC, 1)                                           AS avg_days_vs_estimate
    FROM olist_sellers_dataset s
    JOIN olist_order_items_dataset i    ON s.seller_id = i.seller_id
    JOIN olist_orders_dataset o         ON i.order_id = o.order_id
    JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
    JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY s.seller_id, s.seller_state
    HAVING COUNT(DISTINCT o.order_id) >= 20
)
SELECT *
FROM seller_metrics
WHERE avg_review < 3.0
ORDER BY revenue DESC;


-- 5.3 Seller performance tier classification
WITH seller_scores AS (
    SELECT
        s.seller_id,
        COUNT(DISTINCT o.order_id)    AS orders,
        AVG(r.review_score)           AS avg_review,
        SUM(p.payment_value)          AS revenue,
        AVG(
            EXTRACT(EPOCH FROM (
                o.order_delivered_customer_date - o.order_purchase_timestamp
            )) / 86400
        )                             AS avg_delivery_days
    FROM olist_sellers_dataset s
    JOIN olist_order_items_dataset i    ON s.seller_id = i.seller_id
    JOIN olist_orders_dataset o         ON i.order_id = o.order_id
    JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
    JOIN olist_order_reviews_dataset r  ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY s.seller_id
    HAVING COUNT(DISTINCT o.order_id) >= 10
)
SELECT
    seller_id,
    ROUND(orders::NUMERIC, 0)           AS orders,
    ROUND(avg_review::NUMERIC, 2)       AS avg_review,
    ROUND(revenue::NUMERIC, 2)          AS revenue,
    ROUND(avg_delivery_days::NUMERIC,1) AS avg_delivery_days,
    CASE
        WHEN avg_review >= 4.0 AND avg_delivery_days <= 10 THEN 'Platinum'
        WHEN avg_review >= 3.5 AND avg_delivery_days <= 14 THEN 'Gold'
        WHEN avg_review >= 3.0 AND avg_delivery_days <= 20 THEN 'Silver'
        ELSE 'At Risk'
    END                                 AS seller_tier,
    NTILE(4) OVER (ORDER BY revenue DESC) AS revenue_quartile
FROM seller_scores
ORDER BY revenue DESC;


-- ============================================================
-- SECTION 6: CUSTOMER BEHAVIOUR & REPEAT PURCHASE ANALYSIS
-- ============================================================

-- 6.1 Repeat vs one-time buyers
WITH customer_orders AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id)              AS order_count,
        ROUND(SUM(p.payment_value)::NUMERIC, 2) AS lifetime_value
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o         ON c.customer_id = o.customer_id
    JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    CASE
        WHEN order_count = 1              THEN 'One-time buyer'
        WHEN order_count = 2              THEN '2 orders'
        WHEN order_count BETWEEN 3 AND 5  THEN '3-5 orders'
        ELSE '6+ orders'
    END                                       AS buyer_segment,
    COUNT(customer_unique_id)                 AS customers,
    ROUND(AVG(lifetime_value)::NUMERIC, 2)    AS avg_lifetime_value,
    ROUND(SUM(lifetime_value)::NUMERIC, 2)    AS total_revenue
FROM customer_orders
GROUP BY buyer_segment
ORDER BY avg_lifetime_value DESC;


-- 6.2 Average days between first and second order
-- PostgreSQL: EXTRACT(EPOCH FROM interval) / 86400 replaces JULIANDAY subtraction
WITH customer_order_dates AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id
            ORDER BY o.order_purchase_timestamp
        ) AS order_rank
    FROM olist_customers_dataset c
    JOIN olist_orders_dataset o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
),
first_and_second AS (
    SELECT
        customer_unique_id,
        MAX(CASE WHEN order_rank = 1 THEN order_purchase_timestamp END) AS first_order,
        MAX(CASE WHEN order_rank = 2 THEN order_purchase_timestamp END) AS second_order
    FROM customer_order_dates
    GROUP BY customer_unique_id
    HAVING MAX(CASE WHEN order_rank = 2 THEN order_purchase_timestamp END) IS NOT NULL
)
SELECT
    COUNT(customer_unique_id)                AS repeat_customers,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (second_order - first_order)) / 86400
    )::NUMERIC, 0)                           AS avg_days_to_repurchase,
    ROUND(MIN(
        EXTRACT(EPOCH FROM (second_order - first_order)) / 86400
    )::NUMERIC, 0)                           AS min_days_to_repurchase,
    ROUND(MAX(
        EXTRACT(EPOCH FROM (second_order - first_order)) / 86400
    )::NUMERIC, 0)                           AS max_days_to_repurchase
FROM first_and_second;


-- 6.3 Customer geography
SELECT
    c.customer_state,
    COUNT(DISTINCT c.customer_unique_id)       AS unique_customers,
    COUNT(DISTINCT o.order_id)                 AS total_orders,
    ROUND(SUM(p.payment_value)::NUMERIC, 2)    AS total_revenue,
    ROUND(AVG(p.payment_value)::NUMERIC, 2)    AS avg_order_value,
    RANK() OVER (ORDER BY SUM(p.payment_value) DESC) AS revenue_rank
FROM olist_customers_dataset c
JOIN olist_orders_dataset o         ON c.customer_id = o.customer_id
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY total_revenue DESC;


-- ============================================================
-- SECTION 7: REVIEW SCORE DEEP DIVE
-- ============================================================

-- 7.1 Overall review score distribution
SELECT
    review_score,
    COUNT(*)                                                            AS total_reviews,
    ROUND((COUNT(*) * 100.0 / SUM(COUNT(*)) OVER ())::NUMERIC, 2)     AS pct_of_reviews
FROM olist_order_reviews_dataset
GROUP BY review_score
ORDER BY review_score DESC;


-- 7.2 Review score vs delivery speed buckets
SELECT
    CASE
        WHEN EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400 <= 7  THEN 'Under 7 days'
        WHEN EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400 <= 14 THEN '8-14 days'
        WHEN EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400 <= 21 THEN '15-21 days'
        ELSE 'Over 21 days'
    END                                                                AS delivery_speed,
    COUNT(r.review_id)                                                 AS reviews,
    ROUND(AVG(r.review_score)::NUMERIC, 2)                             AS avg_review_score,
    SUM(CASE WHEN r.review_score <= 2 THEN 1 ELSE 0 END)              AS negative_reviews
FROM olist_orders_dataset o
JOIN olist_order_reviews_dataset r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_speed
ORDER BY avg_review_score DESC;


-- 7.3 Review response rate
SELECT
    ROUND(AVG(
        EXTRACT(EPOCH FROM (
            review_answer_timestamp - review_creation_date
        )) / 86400
    )::NUMERIC, 1)                                                     AS avg_days_to_respond,
    COUNT(*)                                                           AS total_reviews,
    SUM(CASE WHEN review_answer_timestamp IS NOT NULL THEN 1 ELSE 0 END) AS reviews_answered,
    ROUND(
        (SUM(CASE WHEN review_answer_timestamp IS NOT NULL THEN 1 ELSE 0 END) * 100.0
        / COUNT(*))::NUMERIC, 1
    )                                                                  AS response_rate_pct
FROM olist_order_reviews_dataset;


-- ============================================================
-- SECTION 8: EXECUTIVE LEAKAGE SCORECARD
-- ============================================================

WITH base AS (
    SELECT
        COUNT(DISTINCT o.order_id)               AS total_orders,
        ROUND(SUM(p.payment_value)::NUMERIC, 2)  AS gross_revenue
    FROM olist_orders_dataset o
    JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
),
cancelled AS (
    SELECT ROUND(SUM(p.payment_value)::NUMERIC, 2) AS cancelled_revenue
    FROM olist_orders_dataset o
    JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
    WHERE o.order_status = 'canceled'
),
late AS (
    SELECT COUNT(*) AS late_order_count
    FROM olist_orders_dataset
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date > order_estimated_delivery_date
),
low_rated AS (
    SELECT COUNT(DISTINCT o.order_id) AS at_risk_orders
    FROM olist_orders_dataset o
    JOIN olist_order_reviews_dataset r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND r.review_score <= 2
)
SELECT
    b.total_orders,
    b.gross_revenue,
    c.cancelled_revenue                                                    AS revenue_lost_to_cancellations,
    ROUND((c.cancelled_revenue * 100.0 / b.gross_revenue)::NUMERIC, 2)    AS cancellation_leakage_pct,
    l.late_order_count,
    ROUND((l.late_order_count * 100.0 / b.total_orders)::NUMERIC, 2)      AS late_delivery_pct,
    lr.at_risk_orders                                                      AS orders_with_score_1_or_2,
    ROUND((lr.at_risk_orders * 100.0 / b.total_orders)::NUMERIC, 2)       AS dissatisfaction_pct
FROM base b, cancelled c, late l, low_rated lr;

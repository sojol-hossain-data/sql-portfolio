-- =====================================================================
-- 8 Week SQL Challenge — Case Study #7: Balanced Tree Clothing Co.
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions)
-- How to run: run your setup script first, then this file.
-- Every query below only READS the 4 tables; nothing is created or changed.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-7/
--
-- Data notes (found while exploring):
--   * 15,095 sales rows, 2,500 transactions, 12 products,
--     1 Jan 2021 to 30 Mar 2021.
--   * discount is a PERCENTAGE (17 = 17% off), applied to every product
--     in the transaction. Each transaction has one discount and one
--     member value. No product appears twice in the same transaction.
--   * Revenue before discount = qty * price.
--     Discount amount        = qty * price * discount / 100.
--   * member holds 't' / 'f' in the case study. The expression
--     CAST(member AS CHAR) IN ('t', '1') counts a member whether the
--     column holds 't' or 1, so the queries work either way.
-- =====================================================================
USE balanced_tree;


-- =====================================================================
-- A. HIGH LEVEL SALES ANALYSIS
-- =====================================================================

-- A1. What was the total quantity sold for all products?
SELECT SUM(qty) AS total_quantity
FROM sales;


-- A2. What is the total generated revenue for all products before
--     discounts?
SELECT SUM(qty * price) AS revenue_before_discount
FROM sales;


-- A3. What was the total discount amount for all products?
SELECT ROUND(SUM(qty * price * discount / 100), 2) AS total_discount
FROM sales;


-- =====================================================================
-- B. TRANSACTION ANALYSIS
-- =====================================================================

-- B1. How many unique transactions were there?
SELECT COUNT(DISTINCT txn_id) AS unique_transactions
FROM sales;


-- B2. What is the average unique products purchased in each transaction?
SELECT ROUND(AVG(unique_products), 2) AS avg_unique_products
FROM (
  SELECT txn_id, COUNT(DISTINCT prod_id) AS unique_products
  FROM sales
  GROUP BY txn_id
) AS per_txn;


-- B3. What are the 25th, 50th and 75th percentile values for the revenue
--     per transaction?
-- MySQL has no PERCENTILE_CONT, so the percentiles are calculated the same
-- way: rank the transactions by revenue and interpolate between the two
-- nearest values. Shown before and after discount.
WITH txn_revenue AS (
  SELECT txn_id,
         SUM(qty * price)                             AS gross_revenue,
         SUM(qty * price * (1 - discount / 100))      AS net_revenue
  FROM sales
  GROUP BY txn_id
),
ranked AS (
  SELECT gross_revenue,
         net_revenue,
         ROW_NUMBER() OVER (ORDER BY gross_revenue) AS gross_rank,
         ROW_NUMBER() OVER (ORDER BY net_revenue)   AS net_rank,
         COUNT(*) OVER ()                           AS n
  FROM txn_revenue
),
pcts AS (
  SELECT 25 AS pct UNION ALL SELECT 50 UNION ALL SELECT 75
),
positions AS (
  -- Position of the percentile in the ranked list (1-based)
  SELECT p.pct,
         1 + (p.pct / 100) * (MAX(r.n) - 1) AS pos
  FROM pcts p CROSS JOIN ranked r
  GROUP BY p.pct
)
SELECT ps.pct AS percentile,
       ROUND(MAX(CASE WHEN r.gross_rank = FLOOR(ps.pos) THEN r.gross_revenue END)
             + (ps.pos - FLOOR(ps.pos))
             * (MAX(CASE WHEN r.gross_rank = CEIL(ps.pos)  THEN r.gross_revenue END)
              - MAX(CASE WHEN r.gross_rank = FLOOR(ps.pos) THEN r.gross_revenue END)), 2)
         AS revenue_before_discount,
       ROUND(MAX(CASE WHEN r.net_rank = FLOOR(ps.pos) THEN r.net_revenue END)
             + (ps.pos - FLOOR(ps.pos))
             * (MAX(CASE WHEN r.net_rank = CEIL(ps.pos)  THEN r.net_revenue END)
              - MAX(CASE WHEN r.net_rank = FLOOR(ps.pos) THEN r.net_revenue END)), 2)
         AS revenue_after_discount
FROM positions ps
CROSS JOIN ranked r
GROUP BY ps.pct, ps.pos
ORDER BY ps.pct;


-- B4. What is the average discount value per transaction?
SELECT ROUND(AVG(txn_discount), 2) AS avg_discount_per_transaction
FROM (
  SELECT txn_id, SUM(qty * price * discount / 100) AS txn_discount
  FROM sales
  GROUP BY txn_id
) AS per_txn;


-- B5. What is the percentage split of all transactions for members vs
--     non-members?
WITH txn_member AS (
  SELECT DISTINCT txn_id,
         CASE WHEN CAST(member AS CHAR) IN ('t', '1') THEN 'Member' ELSE 'Non-member' END AS member_type
  FROM sales
)
SELECT member_type,
       COUNT(*)                                          AS transactions,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct_of_transactions
FROM txn_member
GROUP BY member_type
ORDER BY member_type;


-- B6. What is the average revenue for member transactions and non-member
--     transactions?
WITH txn_revenue AS (
  SELECT txn_id,
         CASE WHEN CAST(MAX(member) AS CHAR) IN ('t', '1') THEN 'Member' ELSE 'Non-member' END AS member_type,
         SUM(qty * price)                          AS gross_revenue,
         SUM(qty * price * (1 - discount / 100))   AS net_revenue
  FROM sales
  GROUP BY txn_id
)
SELECT member_type,
       ROUND(AVG(gross_revenue), 2) AS avg_revenue_before_discount,
       ROUND(AVG(net_revenue), 2)   AS avg_revenue_after_discount
FROM txn_revenue
GROUP BY member_type
ORDER BY member_type;


-- =====================================================================
-- C. PRODUCT ANALYSIS
-- (revenue = before discount, as in A2, unless stated)
-- =====================================================================

-- C1. What are the top 3 products by total revenue before discount?
SELECT pd.product_name,
       SUM(s.qty * s.price) AS revenue_before_discount
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.product_name
ORDER BY revenue_before_discount DESC
LIMIT 3;


-- C2. What is the total quantity, revenue and discount for each segment?
SELECT pd.segment_name,
       SUM(s.qty)                                          AS total_quantity,
       SUM(s.qty * s.price)                                AS revenue_before_discount,
       ROUND(SUM(s.qty * s.price * s.discount / 100), 2)   AS total_discount
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.segment_name
ORDER BY revenue_before_discount DESC;


-- C3. What is the top selling product for each segment?
-- "Top selling" = highest quantity sold. RANK keeps ties.
WITH product_qty AS (
  SELECT pd.segment_name,
         pd.product_name,
         SUM(s.qty) AS total_quantity,
         RANK() OVER (PARTITION BY pd.segment_name ORDER BY SUM(s.qty) DESC) AS rnk
  FROM sales s
  JOIN product_details pd ON s.prod_id = pd.product_id
  GROUP BY pd.segment_name, pd.product_name
)
SELECT segment_name, product_name, total_quantity
FROM product_qty
WHERE rnk = 1
ORDER BY total_quantity DESC;


-- C4. What is the total quantity, revenue and discount for each category?
SELECT pd.category_name,
       SUM(s.qty)                                          AS total_quantity,
       SUM(s.qty * s.price)                                AS revenue_before_discount,
       ROUND(SUM(s.qty * s.price * s.discount / 100), 2)   AS total_discount
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.category_name
ORDER BY revenue_before_discount DESC;


-- C5. What is the top selling product for each category?
WITH product_qty AS (
  SELECT pd.category_name,
         pd.product_name,
         SUM(s.qty) AS total_quantity,
         RANK() OVER (PARTITION BY pd.category_name ORDER BY SUM(s.qty) DESC) AS rnk
  FROM sales s
  JOIN product_details pd ON s.prod_id = pd.product_id
  GROUP BY pd.category_name, pd.product_name
)
SELECT category_name, product_name, total_quantity
FROM product_qty
WHERE rnk = 1
ORDER BY total_quantity DESC;


-- C6. What is the percentage split of revenue by product for each segment?
SELECT pd.segment_name,
       pd.product_name,
       SUM(s.qty * s.price) AS revenue_before_discount,
       ROUND(100 * SUM(s.qty * s.price)
                 / SUM(SUM(s.qty * s.price)) OVER (PARTITION BY pd.segment_name), 2) AS pct_of_segment
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.segment_name, pd.product_name
ORDER BY pd.segment_name, pct_of_segment DESC;


-- C7. What is the percentage split of revenue by segment for each
--     category?
SELECT pd.category_name,
       pd.segment_name,
       SUM(s.qty * s.price) AS revenue_before_discount,
       ROUND(100 * SUM(s.qty * s.price)
                 / SUM(SUM(s.qty * s.price)) OVER (PARTITION BY pd.category_name), 2) AS pct_of_category
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.category_name, pd.segment_name
ORDER BY pd.category_name, pct_of_category DESC;


-- C8. What is the percentage split of total revenue by category?
SELECT pd.category_name,
       SUM(s.qty * s.price) AS revenue_before_discount,
       ROUND(100 * SUM(s.qty * s.price) / SUM(SUM(s.qty * s.price)) OVER (), 2) AS pct_of_total
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
GROUP BY pd.category_name
ORDER BY pct_of_total DESC;


-- C9. What is the total transaction "penetration" for each product?
-- penetration = transactions with at least 1 of the product
--               / total number of transactions
SELECT pd.product_name,
       COUNT(DISTINCT s.txn_id) AS transactions_with_product,
       ROUND(100 * COUNT(DISTINCT s.txn_id)
                 / (SELECT COUNT(DISTINCT txn_id) FROM sales), 2) AS penetration_pct
FROM sales s
JOIN product_details pd ON s.prod_id = pd.product_id
WHERE s.qty >= 1
GROUP BY pd.product_name
ORDER BY penetration_pct DESC;


-- C10. What is the most common combination of at least 1 quantity of any
--      3 products in a 1 single transaction?
-- Self-join the sales table 3 times on the same transaction. The "<"
-- conditions make each set of 3 products appear once (no repeats, no
-- reordered duplicates). RANK keeps ties.
WITH combos AS (
  SELECT s1.prod_id AS p1,
         s2.prod_id AS p2,
         s3.prod_id AS p3,
         COUNT(*)   AS times_bought_together
  FROM sales s1
  JOIN sales s2 ON s1.txn_id = s2.txn_id AND s1.prod_id < s2.prod_id
  JOIN sales s3 ON s1.txn_id = s3.txn_id AND s2.prod_id < s3.prod_id
  WHERE s1.qty >= 1 AND s2.qty >= 1 AND s3.qty >= 1
  GROUP BY s1.prod_id, s2.prod_id, s3.prod_id
),
ranked AS (
  SELECT *, RANK() OVER (ORDER BY times_bought_together DESC) AS rnk
  FROM combos
)
SELECT d1.product_name AS product_1,
       d2.product_name AS product_2,
       d3.product_name AS product_3,
       r.times_bought_together
FROM ranked r
JOIN product_details d1 ON r.p1 = d1.product_id
JOIN product_details d2 ON r.p2 = d2.product_id
JOIN product_details d3 ON r.p3 = d3.product_id
WHERE r.rnk = 1;


-- =====================================================================
-- BONUS: Recreate product_details from product_hierarchy and
--        product_prices in a single query.
-- The hierarchy goes Category (top) -> Segment -> Style. Each price row's
-- id is the style id, so join style -> segment -> category.
-- =====================================================================
SELECT pp.product_id,
       pp.price,
       CONCAT(style.level_text, ' ', segment.level_text, ' - ', category.level_text) AS product_name,
       category.id          AS category_id,
       segment.id           AS segment_id,
       style.id             AS style_id,
       category.level_text  AS category_name,
       segment.level_text   AS segment_name,
       style.level_text     AS style_name
FROM product_prices pp
JOIN product_hierarchy style    ON pp.id = style.id
JOIN product_hierarchy segment  ON style.parent_id = segment.id
JOIN product_hierarchy category ON segment.parent_id = category.id
ORDER BY style.id;


-- Check: the rebuilt rows match product_details exactly (expect 12 / 12).
WITH rebuilt AS (
  SELECT pp.product_id,
         pp.price,
         CONCAT(style.level_text, ' ', segment.level_text, ' - ', category.level_text) AS product_name,
         category.id AS category_id, segment.id AS segment_id, style.id AS style_id,
         category.level_text AS category_name, segment.level_text AS segment_name,
         style.level_text AS style_name
  FROM product_prices pp
  JOIN product_hierarchy style    ON pp.id = style.id
  JOIN product_hierarchy segment  ON style.parent_id = segment.id
  JOIN product_hierarchy category ON segment.parent_id = category.id
)
SELECT COUNT(*) AS matching_rows,
       (SELECT COUNT(*) FROM product_details) AS rows_in_product_details
FROM rebuilt r
JOIN product_details pd
  ON  r.product_id = pd.product_id AND r.price = pd.price
  AND r.product_name = pd.product_name
  AND r.category_id = pd.category_id AND r.segment_id = pd.segment_id
  AND r.style_id = pd.style_id
  AND r.category_name = pd.category_name AND r.segment_name = pd.segment_name
  AND r.style_name = pd.style_name;


-- =====================================================================
-- EXTRA: one monthly report, as the case study suggests
-- (the key metrics for each month in a single query)
-- =====================================================================
SELECT DATE_FORMAT(start_txn_time, '%Y-%m')                       AS report_month,
       COUNT(DISTINCT txn_id)                                     AS transactions,
       SUM(qty)                                                   AS total_quantity,
       SUM(qty * price)                                           AS revenue_before_discount,
       ROUND(SUM(qty * price * discount / 100), 2)                AS total_discount,
       ROUND(SUM(qty * price * (1 - discount / 100)), 2)          AS revenue_after_discount,
       ROUND(100 * COUNT(DISTINCT CASE WHEN CAST(member AS CHAR) IN ('t', '1') THEN txn_id END)
                 / COUNT(DISTINCT txn_id), 2)                     AS member_txn_pct
FROM sales
GROUP BY DATE_FORMAT(start_txn_time, '%Y-%m')
ORDER BY report_month;

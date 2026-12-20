-- =====================================================================
-- 8 Week SQL Challenge — Case Study #6: Clique Bait
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions, conditional aggregation)
-- How to run: run your setup script first (unchanged), then this file.
-- The 5 original tables are only READ. The 3 new tables below
-- (product_summary, category_summary, campaign_visits) are the output
-- tables the case study asks for in Parts 2 and 3.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-6/
--
-- Data notes (found while exploring):
--   * 500 users, 1,782 cookies (one user can have several cookies),
--     3,564 visits and 32,734 events from 2020-01-01 to 2020-05-28.
--   * Every cookie in events exists in users, so no visit is lost on JOIN.
--   * A purchase (event_type 3) happens on the Confirmation page, not on a
--     product page. So a product counts as "purchased" when it was added to
--     the cart in a visit that has a purchase event.
--   * event_time is stored as DATETIME (whole seconds), so events inside a
--     visit are ordered by sequence_number, never by time.
-- =====================================================================
USE clique_bait;


-- =====================================================================
-- 1. DIGITAL ANALYSIS
-- =====================================================================

-- 1.1 How many users are there?
SELECT COUNT(DISTINCT user_id) AS total_users
FROM users;


-- 1.2 How many cookies does each user have on average?
SELECT ROUND(AVG(cookies), 2) AS avg_cookies_per_user
FROM (
  SELECT user_id, COUNT(DISTINCT cookie_id) AS cookies
  FROM users
  GROUP BY user_id
) AS per_user;


-- 1.3 What is the unique number of visits by all users per month?
SELECT MONTH(e.event_time)        AS month_number,
       MONTHNAME(e.event_time)    AS month_name,
       COUNT(DISTINCT e.visit_id) AS unique_visits
FROM events e
JOIN users u ON e.cookie_id = u.cookie_id
GROUP BY MONTH(e.event_time), MONTHNAME(e.event_time)
ORDER BY month_number;


-- 1.4 What is the number of events for each event type?
SELECT e.event_type,
       ei.event_name,
       COUNT(*) AS event_count
FROM events e
JOIN event_identifier ei ON e.event_type = ei.event_type
GROUP BY e.event_type, ei.event_name
ORDER BY e.event_type;


-- 1.5 What is the percentage of visits which have a purchase event?
SELECT ROUND(100 * COUNT(DISTINCT CASE WHEN event_type = 3 THEN visit_id END)
                 / COUNT(DISTINCT visit_id), 2) AS purchase_visit_pct
FROM events;


-- 1.6 What is the percentage of visits which view the checkout page but do
--     not have a purchase event?
-- Shown two ways: as a share of the visits that reached checkout (the
-- checkout drop-off rate) and as a share of all visits.
WITH visit_flags AS (
  SELECT visit_id,
         MAX(CASE WHEN page_id = 12 AND event_type = 1 THEN 1 ELSE 0 END) AS viewed_checkout,
         MAX(CASE WHEN event_type = 3 THEN 1 ELSE 0 END)                  AS purchased
  FROM events
  GROUP BY visit_id
)
SELECT SUM(viewed_checkout)                                    AS checkout_visits,
       SUM(viewed_checkout = 1 AND purchased = 0)              AS checkout_no_purchase,
       ROUND(100 * SUM(viewed_checkout = 1 AND purchased = 0)
                 / SUM(viewed_checkout), 2)                    AS pct_of_checkout_visits,
       ROUND(100 * SUM(viewed_checkout = 1 AND purchased = 0)
                 / COUNT(*), 2)                                AS pct_of_all_visits
FROM visit_flags;


-- 1.7 What are the top 3 pages by number of views?
SELECT ph.page_name,
       COUNT(*) AS page_views
FROM events e
JOIN page_hierarchy ph ON e.page_id = ph.page_id
WHERE e.event_type = 1
GROUP BY ph.page_name
ORDER BY page_views DESC
LIMIT 3;


-- 1.8 What is the number of views and cart adds for each product category?
SELECT ph.product_category,
       SUM(CASE WHEN e.event_type = 1 THEN 1 ELSE 0 END) AS page_views,
       SUM(CASE WHEN e.event_type = 2 THEN 1 ELSE 0 END) AS cart_adds
FROM events e
JOIN page_hierarchy ph ON e.page_id = ph.page_id
WHERE ph.product_category IS NOT NULL
GROUP BY ph.product_category
ORDER BY page_views DESC;


-- 1.9 What are the top 3 products by purchases?
-- A product is purchased when it was added to the cart in a visit that
-- ends with a purchase event.
SELECT ph.page_name AS product,
       COUNT(*)     AS purchases
FROM events e
JOIN page_hierarchy ph ON e.page_id = ph.page_id
WHERE e.event_type = 2
  AND e.visit_id IN (SELECT visit_id FROM events WHERE event_type = 3)
GROUP BY ph.page_name
ORDER BY purchases DESC
LIMIT 3;


-- =====================================================================
-- 2. PRODUCT FUNNEL ANALYSIS
-- One query creates the product-level output table:
--   views, cart adds, abandoned (added but not purchased), purchases.
-- =====================================================================
DROP TABLE IF EXISTS product_summary;
CREATE TABLE product_summary AS
WITH purchase_visits AS (
  SELECT DISTINCT visit_id
  FROM events
  WHERE event_type = 3
),
product_events AS (
  SELECT e.visit_id,
         e.event_type,
         ph.product_id,
         ph.page_name        AS product_name,
         ph.product_category,
         CASE WHEN pv.visit_id IS NOT NULL THEN 1 ELSE 0 END AS purchase_visit
  FROM events e
  JOIN page_hierarchy ph ON e.page_id = ph.page_id
  LEFT JOIN purchase_visits pv ON e.visit_id = pv.visit_id
  WHERE ph.product_id IS NOT NULL
)
SELECT product_id,
       product_name,
       product_category,
       SUM(CASE WHEN event_type = 1 THEN 1 ELSE 0 END)                         AS views,
       SUM(CASE WHEN event_type = 2 THEN 1 ELSE 0 END)                         AS cart_adds,
       SUM(CASE WHEN event_type = 2 AND purchase_visit = 0 THEN 1 ELSE 0 END)  AS abandoned,
       SUM(CASE WHEN event_type = 2 AND purchase_visit = 1 THEN 1 ELSE 0 END)  AS purchases
FROM product_events
GROUP BY product_id, product_name, product_category
ORDER BY product_id;

SELECT * FROM product_summary;


-- Additionally, the same funnel aggregated by product category.
DROP TABLE IF EXISTS category_summary;
CREATE TABLE category_summary AS
WITH purchase_visits AS (
  SELECT DISTINCT visit_id
  FROM events
  WHERE event_type = 3
)
SELECT ph.product_category,
       SUM(CASE WHEN e.event_type = 1 THEN 1 ELSE 0 END)                               AS views,
       SUM(CASE WHEN e.event_type = 2 THEN 1 ELSE 0 END)                               AS cart_adds,
       SUM(CASE WHEN e.event_type = 2 AND pv.visit_id IS NULL     THEN 1 ELSE 0 END)   AS abandoned,
       SUM(CASE WHEN e.event_type = 2 AND pv.visit_id IS NOT NULL THEN 1 ELSE 0 END)   AS purchases
FROM events e
JOIN page_hierarchy ph ON e.page_id = ph.page_id
LEFT JOIN purchase_visits pv ON e.visit_id = pv.visit_id
WHERE ph.product_category IS NOT NULL
GROUP BY ph.product_category
ORDER BY views DESC;

SELECT * FROM category_summary;


-- 2.1 Which product had the most views, cart adds and purchases?
SELECT 'most views' AS measure, product_name, views AS value
FROM (SELECT product_name, views FROM product_summary ORDER BY views DESC LIMIT 1) v
UNION ALL
SELECT 'most cart adds', product_name, cart_adds
FROM (SELECT product_name, cart_adds FROM product_summary ORDER BY cart_adds DESC LIMIT 1) c
UNION ALL
SELECT 'most purchases', product_name, purchases
FROM (SELECT product_name, purchases FROM product_summary ORDER BY purchases DESC LIMIT 1) p;


-- 2.2 Which product was most likely to be abandoned?
-- "Most likely" = the highest share of cart adds that were abandoned.
SELECT product_name,
       cart_adds,
       abandoned,
       ROUND(100 * abandoned / cart_adds, 2) AS abandon_rate_pct
FROM product_summary
ORDER BY abandon_rate_pct DESC
LIMIT 1;


-- 2.3 Which product had the highest view to purchase percentage?
SELECT product_name,
       views,
       purchases,
       ROUND(100 * purchases / views, 2) AS view_to_purchase_pct
FROM product_summary
ORDER BY view_to_purchase_pct DESC
LIMIT 1;


-- 2.4 What is the average conversion rate from view to cart add?
-- 2.5 What is the average conversion rate from cart add to purchase?
-- Average of the 9 product rates (as the question asks), with the overall
-- rate (total / total) shown next to it for comparison.
SELECT ROUND(AVG(100 * cart_adds / views), 2)         AS avg_view_to_cart_pct,
       ROUND(AVG(100 * purchases / cart_adds), 2)     AS avg_cart_to_purchase_pct,
       ROUND(100 * SUM(cart_adds) / SUM(views), 2)    AS overall_view_to_cart_pct,
       ROUND(100 * SUM(purchases) / SUM(cart_adds), 2) AS overall_cart_to_purchase_pct
FROM product_summary;


-- =====================================================================
-- 3. CAMPAIGNS ANALYSIS
-- One row per visit_id with: user_id, visit_id, visit_start_time,
-- page_views, cart_adds, purchase (1/0), campaign_name, impression,
-- click and cart_products (products in the order they were added).
-- Campaign end dates are stored as midnight, so the visit DATE is compared
-- with the campaign dates; otherwise visits on the last day of a campaign
-- would be dropped.
-- =====================================================================
DROP TABLE IF EXISTS campaign_visits;
CREATE TABLE campaign_visits AS
WITH visit_summary AS (
  SELECT u.user_id,
         e.visit_id,
         MIN(e.event_time)                                          AS visit_start_time,
         SUM(CASE WHEN e.event_type = 1 THEN 1 ELSE 0 END)          AS page_views,
         SUM(CASE WHEN e.event_type = 2 THEN 1 ELSE 0 END)          AS cart_adds,
         MAX(CASE WHEN e.event_type = 3 THEN 1 ELSE 0 END)          AS purchase,
         SUM(CASE WHEN e.event_type = 4 THEN 1 ELSE 0 END)          AS impression,
         SUM(CASE WHEN e.event_type = 5 THEN 1 ELSE 0 END)          AS click,
         GROUP_CONCAT(CASE WHEN e.event_type = 2 THEN ph.page_name END
                      ORDER BY e.sequence_number SEPARATOR ', ')    AS cart_products
  FROM events e
  JOIN users u           ON e.cookie_id = u.cookie_id
  JOIN page_hierarchy ph ON e.page_id = ph.page_id
  GROUP BY u.user_id, e.visit_id
)
SELECT vs.user_id,
       vs.visit_id,
       vs.visit_start_time,
       vs.page_views,
       vs.cart_adds,
       vs.purchase,
       ci.campaign_name,
       vs.impression,
       vs.click,
       vs.cart_products
FROM visit_summary vs
LEFT JOIN campaign_identifier ci
       ON DATE(vs.visit_start_time) BETWEEN ci.start_date AND ci.end_date;

SELECT * FROM campaign_visits ORDER BY user_id, visit_start_time LIMIT 10;


-- ---------------------------------------------------------------------
-- INSIGHT 1: Do ad impressions and clicks lead to more purchases?
-- Visits split into 3 groups: no impression, impression without a click,
-- impression and click.
-- ---------------------------------------------------------------------
SELECT CASE WHEN impression = 0 THEN '1. No impression'
            WHEN click = 0      THEN '2. Impression, no click'
            ELSE                     '3. Impression + click' END   AS ad_group,
       COUNT(*)                                                    AS visits,
       ROUND(100 * AVG(purchase), 2)                               AS purchase_rate_pct,
       ROUND(AVG(page_views), 2)                                   AS avg_page_views,
       ROUND(AVG(cart_adds), 2)                                    AS avg_cart_adds
FROM campaign_visits
GROUP BY ad_group
ORDER BY ad_group;


-- ---------------------------------------------------------------------
-- INSIGHT 2: How does each campaign compare?
-- ---------------------------------------------------------------------
SELECT COALESCE(campaign_name, 'No campaign')                    AS campaign,
       COUNT(*)                                                  AS visits,
       ROUND(100 * AVG(purchase), 2)                             AS purchase_rate_pct,
       ROUND(AVG(cart_adds), 2)                                  AS avg_cart_adds,
       ROUND(100 * AVG(impression > 0), 2)                       AS impression_rate_pct,
       ROUND(100 * SUM(click) / NULLIF(SUM(impression), 0), 2)   AS click_through_pct
FROM campaign_visits
GROUP BY campaign
ORDER BY MIN(visit_start_time);


-- ---------------------------------------------------------------------
-- INSIGHT 3: Uplift in purchase rate during campaigns, for users who
-- received an impression in that campaign period vs users who did not.
-- ---------------------------------------------------------------------
WITH user_campaign AS (
  SELECT campaign_name,
         user_id,
         MAX(impression > 0)  AS got_impression,
         AVG(purchase)        AS user_purchase_rate,
         MIN(visit_start_time) AS first_visit
  FROM campaign_visits
  WHERE campaign_name IS NOT NULL
  GROUP BY campaign_name, user_id
)
SELECT campaign_name,
       SUM(got_impression = 1)                                                   AS users_with_impression,
       SUM(got_impression = 0)                                                   AS users_without,
       ROUND(100 * AVG(CASE WHEN got_impression = 1 THEN user_purchase_rate END), 2) AS purchase_rate_with_pct,
       ROUND(100 * AVG(CASE WHEN got_impression = 0 THEN user_purchase_rate END), 2) AS purchase_rate_without_pct
FROM user_campaign
GROUP BY campaign_name
ORDER BY MIN(first_visit);


-- ---------------------------------------------------------------------
-- INSIGHT 4: The more products in the cart, the more likely a purchase?
-- ---------------------------------------------------------------------
SELECT CASE WHEN cart_adds = 0 THEN '0'
            WHEN cart_adds <= 2 THEN '1-2'
            WHEN cart_adds <= 4 THEN '3-4'
            ELSE '5+' END                     AS cart_size,
       COUNT(*)                               AS visits,
       ROUND(100 * AVG(purchase), 2)          AS purchase_rate_pct
FROM campaign_visits
GROUP BY cart_size
ORDER BY cart_size;


-- ---------------------------------------------------------------------
-- INSIGHT 5: Where in the funnel do visits drop off?
-- ---------------------------------------------------------------------
WITH visit_steps AS (
  SELECT visit_id,
         MAX(CASE WHEN ph.product_id IS NOT NULL AND e.event_type = 1 THEN 1 ELSE 0 END) AS viewed_product,
         MAX(CASE WHEN e.event_type = 2 THEN 1 ELSE 0 END)                               AS added_to_cart,
         MAX(CASE WHEN e.page_id = 12 AND e.event_type = 1 THEN 1 ELSE 0 END)            AS reached_checkout,
         MAX(CASE WHEN e.event_type = 3 THEN 1 ELSE 0 END)                               AS purchased
  FROM events e
  JOIN page_hierarchy ph ON e.page_id = ph.page_id
  GROUP BY visit_id
)
SELECT COUNT(*)              AS all_visits,
       SUM(viewed_product)   AS viewed_a_product,
       SUM(added_to_cart)    AS added_to_cart,
       SUM(reached_checkout) AS reached_checkout,
       SUM(purchased)        AS purchased,
       ROUND(100 * SUM(purchased) / COUNT(*), 2) AS visit_to_purchase_pct
FROM visit_steps;

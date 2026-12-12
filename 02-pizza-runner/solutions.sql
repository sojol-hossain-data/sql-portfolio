-- =====================================================================
-- 8 Week SQL Challenge — Case Study #2: Pizza Runner
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions, JSON_TABLE, REGEXP_REPLACE)
-- Setup:     run schema.sql first (creates pizza_runner with the raw data)
-- How to run: run schema.sql first, then this whole file.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-2/
-- =====================================================================
USE pizza_runner;


-- =====================================================================
-- STEP 0. DATA CLEANING
-- "You might want to investigate the data, you may want to do something
--  with some of those null values and data types in the customer_orders
--  and runner_orders tables!"
-- =====================================================================

-- customer_orders: '', 'null', NULL and 'NaN' all mean "no change".
-- Make them real NULLs, remove spaces from ID lists ('1, 5' -> '1,5'),
-- and give every pizza its own id (order 4 has two identical rows).
DROP TABLE IF EXISTS customer_orders_clean;
CREATE TABLE customer_orders_clean AS
SELECT ROW_NUMBER() OVER (
         ORDER BY order_id, pizza_id,
                  -- tie-break: unchanged pizzas first, so row ids are stable
                  CASE WHEN COALESCE(TRIM(exclusions), '') IN ('', 'null', 'NaN')
                        AND COALESCE(TRIM(extras), '')     IN ('', 'null', 'NaN')
                       THEN 0 ELSE 1 END,
                  exclusions, extras) AS pizza_row_id,
       order_id,
       customer_id,
       pizza_id,
       CASE WHEN exclusions IS NULL OR TRIM(exclusions) IN ('', 'null', 'NaN')
            THEN NULL ELSE REPLACE(exclusions, ' ', '') END AS exclusions,
       CASE WHEN extras IS NULL OR TRIM(extras) IN ('', 'null', 'NaN')
            THEN NULL ELSE REPLACE(extras, ' ', '') END AS extras,
       order_time
FROM customer_orders;

-- runner_orders: text columns become real DATETIME / numbers,
-- 'km' and 'minutes' text is stripped, and empty cancellations become NULL.
-- Safety check: a pickup can never be before its order; if it is, the
-- year is a typo and is moved forward by 1 (no effect on this data).
DROP TABLE IF EXISTS runner_orders_clean;
CREATE TABLE runner_orders_clean AS
SELECT r.order_id,
       r.runner_id,
       CASE
         WHEN r.pickup_time IS NULL OR r.pickup_time IN ('', 'null') THEN NULL
         WHEN CAST(r.pickup_time AS DATETIME) < o.order_time
           THEN DATE_ADD(CAST(r.pickup_time AS DATETIME), INTERVAL 1 YEAR)
         ELSE CAST(r.pickup_time AS DATETIME)
       END AS pickup_time,
       CASE WHEN r.distance IS NULL OR r.distance IN ('', 'null') THEN NULL
            -- strip 'km' and spaces with REPLACE so decimals like 13.4 are kept
            ELSE CAST(TRIM(REPLACE(REPLACE(LOWER(r.distance), 'km', ''), ' ', ''))
                      AS DECIMAL(5,1))
       END AS distance_km,
       CASE WHEN r.duration IS NULL OR r.duration IN ('', 'null') THEN NULL
            ELSE CAST(REGEXP_REPLACE(r.duration, '[^0-9]', '') AS UNSIGNED)
       END AS duration_min,
       CASE WHEN r.cancellation IS NULL OR r.cancellation IN ('', 'null', 'NaN')
            THEN NULL ELSE r.cancellation END AS cancellation
FROM runner_orders r
LEFT JOIN (SELECT order_id, MIN(order_time) AS order_time
           FROM customer_orders
           GROUP BY order_id) o
       ON r.order_id = o.order_id;

-- Helper table: one row per topping in each standard recipe
-- ('1, 2, 3' is turned into rows with JSON_TABLE). Used in Section C.
DROP TABLE IF EXISTS recipe_toppings;
CREATE TABLE recipe_toppings AS
SELECT pr.pizza_id,
       jt.topping_id
FROM pizza_recipes pr
JOIN JSON_TABLE(CONCAT('[', pr.toppings, ']'), '$[*]'
       COLUMNS (topping_id INT PATH '$')) jt;


-- =====================================================================
-- A. PIZZA METRICS
-- "Delivered" means the order was not cancelled.
-- =====================================================================

-- A1. How many pizzas were ordered?
SELECT COUNT(*) AS pizzas_ordered
FROM customer_orders_clean;

-- A2. How many unique customer orders were made?
SELECT COUNT(DISTINCT order_id) AS unique_customer_orders
FROM customer_orders_clean;

-- A3. How many successful orders were delivered by each runner?
SELECT runner_id,
       COUNT(*) AS successful_orders
FROM runner_orders_clean
WHERE cancellation IS NULL
GROUP BY runner_id
ORDER BY runner_id;

-- A4. How many of each type of pizza was delivered?
SELECT pn.pizza_name,
       COUNT(*) AS pizzas_delivered
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
JOIN pizza_names pn        ON c.pizza_id = pn.pizza_id
WHERE r.cancellation IS NULL
GROUP BY pn.pizza_name
ORDER BY pizzas_delivered DESC;

-- A5. How many Vegetarian and Meatlovers were ordered by each customer?
SELECT customer_id,
       SUM(CASE WHEN pizza_id = 1 THEN 1 ELSE 0 END) AS meatlovers,
       SUM(CASE WHEN pizza_id = 2 THEN 1 ELSE 0 END) AS vegetarian
FROM customer_orders_clean
GROUP BY customer_id
ORDER BY customer_id;

-- A6. What was the maximum number of pizzas delivered in a single order?
SELECT MAX(pizzas_in_order) AS max_pizzas_in_single_order
FROM (
  SELECT c.order_id,
         COUNT(*) AS pizzas_in_order
  FROM customer_orders_clean c
  JOIN runner_orders_clean r ON c.order_id = r.order_id
  WHERE r.cancellation IS NULL
  GROUP BY c.order_id
) AS delivered_orders;

-- A7. For each customer, how many delivered pizzas had at least 1 change
--     and how many had no changes?
SELECT c.customer_id,
       SUM(CASE WHEN c.exclusions IS NOT NULL OR c.extras IS NOT NULL
                THEN 1 ELSE 0 END) AS at_least_1_change,
       SUM(CASE WHEN c.exclusions IS NULL AND c.extras IS NULL
                THEN 1 ELSE 0 END) AS no_changes
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
WHERE r.cancellation IS NULL
GROUP BY c.customer_id
ORDER BY c.customer_id;

-- A8. How many pizzas were delivered that had both exclusions and extras?
SELECT COUNT(*) AS pizzas_with_exclusions_and_extras
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
WHERE r.cancellation IS NULL
  AND c.exclusions IS NOT NULL
  AND c.extras     IS NOT NULL;

-- A9. What was the total volume of pizzas ordered for each hour of the day?
SELECT HOUR(order_time) AS hour_of_day,
       COUNT(*)         AS pizzas_ordered
FROM customer_orders_clean
GROUP BY HOUR(order_time)
ORDER BY hour_of_day;

-- A10. What was the volume of orders for each day of the week?
SELECT DAYNAME(order_time)      AS day_of_week,
       COUNT(DISTINCT order_id) AS orders
FROM customer_orders_clean
GROUP BY DAYNAME(order_time), DAYOFWEEK(order_time)
ORDER BY DAYOFWEEK(order_time);


-- =====================================================================
-- B. RUNNER AND CUSTOMER EXPERIENCE
-- =====================================================================

-- B1. How many runners signed up for each 1 week period?
--     (i.e. week starts 2021-01-01)
SELECT FLOOR(DATEDIFF(registration_date, '2021-01-01') / 7) + 1 AS week_number,
       DATE_ADD('2021-01-01',
                INTERVAL FLOOR(DATEDIFF(registration_date, '2021-01-01') / 7) * 7 DAY)
         AS week_start,
       COUNT(*) AS runners_signed_up
FROM runners
GROUP BY week_number, week_start
ORDER BY week_number;

-- B2. What was the average time in minutes it took for each runner to
--     arrive at the Pizza Runner HQ to pickup the order?
-- One row per order first, so an order with 3 pizzas is not counted 3 times.
WITH orders AS (
  SELECT order_id, MIN(order_time) AS order_time
  FROM customer_orders_clean
  GROUP BY order_id
)
SELECT r.runner_id,
       ROUND(AVG(TIMESTAMPDIFF(SECOND, o.order_time, r.pickup_time)) / 60, 1)
         AS avg_minutes_to_pickup
FROM runner_orders_clean r
JOIN orders o ON r.order_id = o.order_id
WHERE r.cancellation IS NULL
GROUP BY r.runner_id
ORDER BY r.runner_id;

-- B3. Is there any relationship between the number of pizzas and how long
--     the order takes to prepare?
-- Preparation time = order placed -> runner picks it up.
WITH order_prep AS (
  SELECT c.order_id,
         COUNT(*) AS pizzas,
         TIMESTAMPDIFF(SECOND, MIN(c.order_time), MIN(r.pickup_time)) / 60
           AS prep_minutes
  FROM customer_orders_clean c
  JOIN runner_orders_clean r ON c.order_id = r.order_id
  WHERE r.cancellation IS NULL
  GROUP BY c.order_id
)
SELECT pizzas,
       COUNT(*)                           AS orders,
       ROUND(AVG(prep_minutes), 1)        AS avg_prep_minutes,
       ROUND(AVG(prep_minutes) / pizzas, 1) AS avg_minutes_per_pizza
FROM order_prep
GROUP BY pizzas
ORDER BY pizzas;
-- Answer: yes. More pizzas take longer: roughly 10 minutes per pizza.

-- B4. What was the average distance travelled for each customer?
-- Distance is per order, so use one row per order (not per pizza).
WITH customer_order_list AS (
  SELECT DISTINCT order_id, customer_id
  FROM customer_orders_clean
)
SELECT col.customer_id,
       ROUND(AVG(r.distance_km), 1) AS avg_distance_km
FROM customer_order_list col
JOIN runner_orders_clean r ON col.order_id = r.order_id
WHERE r.cancellation IS NULL
GROUP BY col.customer_id
ORDER BY col.customer_id;

-- B5. What was the difference between the longest and shortest delivery
--     times for all orders?
SELECT MAX(duration_min) AS longest_min,
       MIN(duration_min) AS shortest_min,
       MAX(duration_min) - MIN(duration_min) AS difference_min
FROM runner_orders_clean
WHERE cancellation IS NULL;

-- B6. What was the average speed for each runner for each delivery and do
--     you notice any trend for these values?
SELECT r.runner_id,
       r.order_id,
       COUNT(c.pizza_row_id)                        AS pizzas,
       r.distance_km,
       r.duration_min,
       ROUND(r.distance_km / (r.duration_min / 60), 1) AS avg_speed_kmh
FROM runner_orders_clean r
JOIN customer_orders_clean c ON r.order_id = c.order_id
WHERE r.cancellation IS NULL
GROUP BY r.runner_id, r.order_id, r.distance_km, r.duration_min
ORDER BY r.runner_id, r.order_id;
-- Trend: runners 1 and 2 got faster with later deliveries (runner 1:
-- 37.5 -> 60 km/h). Runner 2 swings from 35.1 to 93.6 km/h; 93.6 km/h is
-- unrealistic for a city delivery, so that record is worth checking.

-- B7. What is the successful delivery percentage for each runner?
SELECT runner_id,
       COUNT(*) AS assigned_orders,
       SUM(CASE WHEN cancellation IS NULL THEN 1 ELSE 0 END) AS delivered,
       ROUND(100 * SUM(CASE WHEN cancellation IS NULL THEN 1 ELSE 0 END)
                 / COUNT(*), 0) AS success_pct
FROM runner_orders_clean
GROUP BY runner_id
ORDER BY runner_id;


-- =====================================================================
-- C. INGREDIENT OPTIMISATION
-- =====================================================================

-- C1. What are the standard ingredients for each pizza?
SELECT pn.pizza_name,
       GROUP_CONCAT(pt.topping_name ORDER BY pt.topping_name SEPARATOR ', ')
         AS standard_ingredients
FROM recipe_toppings rt
JOIN pizza_names pn    ON rt.pizza_id   = pn.pizza_id
JOIN pizza_toppings pt ON rt.topping_id = pt.topping_id
GROUP BY pn.pizza_name
ORDER BY pn.pizza_name;

-- C2. What was the most commonly added extra?
WITH extras AS (
  SELECT jt.topping_id
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.extras, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  WHERE c.extras IS NOT NULL
)
SELECT pt.topping_name AS most_common_extra,
       COUNT(*)        AS times_added
FROM extras e
JOIN pizza_toppings pt ON e.topping_id = pt.topping_id
GROUP BY pt.topping_name
ORDER BY times_added DESC
LIMIT 1;

-- C3. What was the most common exclusion?
WITH exclusions AS (
  SELECT jt.topping_id
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.exclusions, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  WHERE c.exclusions IS NOT NULL
)
SELECT pt.topping_name AS most_common_exclusion,
       COUNT(*)        AS times_excluded
FROM exclusions e
JOIN pizza_toppings pt ON e.topping_id = pt.topping_id
GROUP BY pt.topping_name
ORDER BY times_excluded DESC
LIMIT 1;

-- C4. Generate an order item for each record in the customers_orders table
--     in the format of one of the following:
--       Meat Lovers
--       Meat Lovers - Exclude Beef
--       Meat Lovers - Extra Bacon
--       Meat Lovers - Exclude Cheese, Bacon - Extra Mushroom, Peppers
WITH excl AS (
  SELECT c.pizza_row_id,
         GROUP_CONCAT(pt.topping_name ORDER BY pt.topping_name SEPARATOR ', ') AS names
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.exclusions, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  JOIN pizza_toppings pt ON jt.topping_id = pt.topping_id
  WHERE c.exclusions IS NOT NULL
  GROUP BY c.pizza_row_id
),
extr AS (
  SELECT c.pizza_row_id,
         GROUP_CONCAT(pt.topping_name ORDER BY pt.topping_name SEPARATOR ', ') AS names
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.extras, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  JOIN pizza_toppings pt ON jt.topping_id = pt.topping_id
  WHERE c.extras IS NOT NULL
  GROUP BY c.pizza_row_id
)
SELECT c.pizza_row_id,
       c.order_id,
       CONCAT(pn.pizza_name,
              CASE WHEN excl.names IS NOT NULL THEN CONCAT(' - Exclude ', excl.names) ELSE '' END,
              CASE WHEN extr.names IS NOT NULL THEN CONCAT(' - Extra ',   extr.names) ELSE '' END)
         AS order_item
FROM customer_orders_clean c
JOIN pizza_names pn ON c.pizza_id = pn.pizza_id
LEFT JOIN excl ON c.pizza_row_id = excl.pizza_row_id
LEFT JOIN extr ON c.pizza_row_id = extr.pizza_row_id
ORDER BY c.pizza_row_id;

-- C5. Generate an alphabetically ordered comma separated ingredient list
--     for each pizza order from the customer_orders table and add a 2x in
--     front of any relevant ingredients
--     For example: "Meat Lovers: 2xBacon, Beef, ... , Salami"
-- Recipe toppings, minus exclusions, plus extras. A topping that is in
-- the recipe AND added as an extra is used twice -> "2x".
WITH ingredients AS (
  SELECT c.pizza_row_id, rt.topping_id                       -- standard recipe
  FROM customer_orders_clean c
  JOIN recipe_toppings rt ON c.pizza_id = rt.pizza_id
  WHERE c.exclusions IS NULL
     OR NOT FIND_IN_SET(rt.topping_id, c.exclusions)          -- minus exclusions
  UNION ALL
  SELECT c.pizza_row_id, jt.topping_id                       -- plus extras
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.extras, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  WHERE c.extras IS NOT NULL
),
counted AS (
  SELECT i.pizza_row_id,
         pt.topping_name,
         COUNT(*) AS qty
  FROM ingredients i
  JOIN pizza_toppings pt ON i.topping_id = pt.topping_id
  GROUP BY i.pizza_row_id, pt.topping_name
)
SELECT c.pizza_row_id,
       c.order_id,
       CONCAT(pn.pizza_name, ': ',
              GROUP_CONCAT(CASE WHEN ct.qty > 1 THEN CONCAT(ct.qty, 'x', ct.topping_name)
                                ELSE ct.topping_name END
                           ORDER BY ct.topping_name SEPARATOR ', ')) AS ingredient_list
FROM customer_orders_clean c
JOIN pizza_names pn ON c.pizza_id = pn.pizza_id
JOIN counted ct     ON c.pizza_row_id = ct.pizza_row_id
GROUP BY c.pizza_row_id, c.order_id, pn.pizza_name
ORDER BY c.pizza_row_id;

-- C6. What is the total quantity of each ingredient used in all delivered
--     pizzas sorted by most frequent first?
WITH ingredients AS (
  SELECT c.pizza_row_id, c.order_id, rt.topping_id
  FROM customer_orders_clean c
  JOIN recipe_toppings rt ON c.pizza_id = rt.pizza_id
  WHERE c.exclusions IS NULL
     OR NOT FIND_IN_SET(rt.topping_id, c.exclusions)
  UNION ALL
  SELECT c.pizza_row_id, c.order_id, jt.topping_id
  FROM customer_orders_clean c
  JOIN JSON_TABLE(CONCAT('[', c.extras, ']'), '$[*]'
         COLUMNS (topping_id INT PATH '$')) jt
  WHERE c.extras IS NOT NULL
)
SELECT pt.topping_name AS ingredient,
       COUNT(*)        AS total_quantity
FROM ingredients i
JOIN runner_orders_clean r ON i.order_id = r.order_id
JOIN pizza_toppings pt     ON i.topping_id = pt.topping_id
WHERE r.cancellation IS NULL
GROUP BY pt.topping_name
ORDER BY total_quantity DESC, ingredient;


-- =====================================================================
-- D. PRICING AND RATINGS
-- =====================================================================

-- D1. If a Meat Lovers pizza costs $12 and Vegetarian costs $10 and there
--     were no charges for changes - how much money has Pizza Runner made
--     so far if there are no delivery fees?
SELECT SUM(CASE WHEN c.pizza_id = 1 THEN 12 ELSE 10 END) AS revenue_dollars
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
WHERE r.cancellation IS NULL;

-- D2. What if there was an additional $1 charge for any pizza extras?
--     - Add cheese is $1 extra
-- Number of extras on a pizza = number of commas + 1.
SELECT SUM(CASE WHEN c.pizza_id = 1 THEN 12 ELSE 10 END
           + CASE WHEN c.extras IS NULL THEN 0
                  ELSE CHAR_LENGTH(c.extras) - CHAR_LENGTH(REPLACE(c.extras, ',', '')) + 1
             END) AS revenue_with_extras_dollars
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
WHERE r.cancellation IS NULL;

-- D3. The Pizza Runner team now wants to add an additional ratings system
--     that allows customers to rate their runner, how would you design an
--     additional table for this new dataset - generate a schema for this
--     new table and insert your own data for ratings for each successful
--     customer order between 1 to 5.
-- Design: one rating per order; rating limited to 1-5; optional comment.
-- (Ratings below are sample data.)
DROP TABLE IF EXISTS runner_ratings;
CREATE TABLE runner_ratings (
  order_id    INT          NOT NULL PRIMARY KEY,
  rating      TINYINT      NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment     VARCHAR(255) NULL,
  rated_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO runner_ratings (order_id, rating, comment) VALUES
  (1,  5, 'Fast and friendly'),
  (2,  4, NULL),
  (3,  4, 'Pizza still hot'),
  (4,  3, 'Took a while'),
  (5,  5, NULL),
  (7,  5, 'Very quick'),
  (8,  4, NULL),
  (10, 5, 'Great service');

SELECT * FROM runner_ratings ORDER BY order_id;

-- D4. Using your newly generated table - can you join all of the
--     information together to form a table which has the following
--     information for successful deliveries?
--     customer_id, order_id, runner_id, rating, order_time, pickup_time,
--     Time between order and pickup, Delivery duration, Average speed,
--     Total number of pizzas
SELECT c.customer_id,
       c.order_id,
       r.runner_id,
       rr.rating,
       MIN(c.order_time) AS order_time,
       r.pickup_time,
       ROUND(TIMESTAMPDIFF(SECOND, MIN(c.order_time), r.pickup_time) / 60, 1)
         AS time_between_order_and_pickup_min,
       r.duration_min AS delivery_duration_min,
       ROUND(r.distance_km / (r.duration_min / 60), 1) AS avg_speed_kmh,
       COUNT(*) AS total_pizzas
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
JOIN runner_ratings rr     ON c.order_id = rr.order_id
WHERE r.cancellation IS NULL
GROUP BY c.customer_id, c.order_id, r.runner_id, rr.rating,
         r.pickup_time, r.duration_min, r.distance_km
ORDER BY c.order_id;

-- D5. If a Meat Lovers pizza was $12 and Vegetarian $10 fixed prices with
--     no cost for extras and each runner is paid $0.30 per kilometre
--     traveled - how much money does Pizza Runner have left over after
--     these deliveries?
WITH revenue AS (
  SELECT SUM(CASE WHEN c.pizza_id = 1 THEN 12 ELSE 10 END) AS pizza_revenue
  FROM customer_orders_clean c
  JOIN runner_orders_clean r ON c.order_id = r.order_id
  WHERE r.cancellation IS NULL
),
runner_pay AS (
  SELECT SUM(distance_km) * 0.30 AS runner_cost
  FROM runner_orders_clean
  WHERE cancellation IS NULL
)
SELECT rv.pizza_revenue,
       ROUND(rp.runner_cost, 2)                    AS runner_cost,
       ROUND(rv.pizza_revenue - rp.runner_cost, 2) AS money_left_over
FROM revenue rv
CROSS JOIN runner_pay rp;

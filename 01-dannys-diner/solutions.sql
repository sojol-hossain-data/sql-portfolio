-- =====================================================
-- 8 Week SQL Challenge · Case Study #1: Danny's Diner
-- Solved by: Md Sojol Hossain
-- Engine:    MySQL 8.0 (MySQL Workbench)
-- Run schema.sql first, then this file.
-- =====================================================

USE dannys_diner;

-- -----------------------------------------------------
-- Q1. What is the total amount each customer spent at the restaurant?
-- Result: A $76 · B $74 · C $36
-- -----------------------------------------------------
SELECT s.customer_id,
       SUM(m.price) AS total_spent
FROM sales s
JOIN menu m ON s.product_id = m.product_id
GROUP BY s.customer_id
ORDER BY s.customer_id;

-- -----------------------------------------------------
-- Q2. How many days has each customer visited the restaurant?
-- COUNT(DISTINCT order_date): two orders on the same day = one visit.
-- Result: A 4 · B 6 · C 2
-- -----------------------------------------------------
SELECT customer_id,
       COUNT(DISTINCT order_date) AS visit_days
FROM sales
GROUP BY customer_id
ORDER BY customer_id;

-- -----------------------------------------------------
-- Q3. What was the first item from the menu purchased by each customer?
-- The data has dates but no times, so same-day items tie.
-- DENSE_RANK keeps the tie; ROW_NUMBER would hide it.
-- Result: A curry + sushi · B curry · C ramen
-- -----------------------------------------------------
WITH ranked AS (
  SELECT s.customer_id,
         m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id
                            ORDER BY s.order_date) AS rnk
  FROM sales s
  JOIN menu m ON s.product_id = m.product_id
)
SELECT customer_id,
       GROUP_CONCAT(DISTINCT product_name ORDER BY product_name) AS first_items
FROM ranked
WHERE rnk = 1
GROUP BY customer_id;

-- -----------------------------------------------------
-- Q4. What is the most purchased item on the menu and how many times
--     was it purchased by all customers?
-- Result: ramen, 8 of 15 orders
-- -----------------------------------------------------
SELECT m.product_name,
       COUNT(*) AS times_purchased
FROM sales s
JOIN menu m ON s.product_id = m.product_id
GROUP BY m.product_name
ORDER BY times_purchased DESC
LIMIT 1;

-- -----------------------------------------------------
-- Q5. Which item was the most popular for each customer?
-- Result: A ramen (3) · B curry, ramen, sushi (2 each) · C ramen (3)
-- -----------------------------------------------------
WITH item_counts AS (
  SELECT s.customer_id,
         m.product_name,
         COUNT(*) AS order_count,
         DENSE_RANK() OVER (PARTITION BY s.customer_id
                            ORDER BY COUNT(*) DESC) AS rnk
  FROM sales s
  JOIN menu m ON s.product_id = m.product_id
  GROUP BY s.customer_id, m.product_name
)
SELECT customer_id, product_name, order_count
FROM item_counts
WHERE rnk = 1
ORDER BY customer_id, product_name;

-- -----------------------------------------------------
-- Q6. Which item was purchased first by the customer after they became a member?
-- Assumption: an order on the join date counts as a member order.
-- Result: A curry (Jan 7) · B sushi (Jan 11)
-- -----------------------------------------------------
WITH after_join AS (
  SELECT s.customer_id,
         s.order_date,
         m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id
                            ORDER BY s.order_date) AS rnk
  FROM sales s
  JOIN members mb ON s.customer_id = mb.customer_id
  JOIN menu m     ON s.product_id  = m.product_id
  WHERE s.order_date >= mb.join_date
)
SELECT customer_id, order_date, product_name
FROM after_join
WHERE rnk = 1
ORDER BY customer_id;

-- -----------------------------------------------------
-- Q7. Which item was purchased just before the customer became a member?
-- Ranking by date DESC makes the latest pre-join visit rank 1.
-- Result: A curry + sushi (Jan 1) · B sushi (Jan 4)
-- -----------------------------------------------------
WITH before_join AS (
  SELECT s.customer_id,
         s.order_date,
         m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id
                            ORDER BY s.order_date DESC) AS rnk
  FROM sales s
  JOIN members mb ON s.customer_id = mb.customer_id
  JOIN menu m     ON s.product_id  = m.product_id
  WHERE s.order_date < mb.join_date
)
SELECT customer_id,
       MAX(order_date) AS order_date,
       GROUP_CONCAT(product_name ORDER BY product_name) AS items
FROM before_join
WHERE rnk = 1
GROUP BY customer_id;

-- -----------------------------------------------------
-- Q8. What is the total items and amount spent for each member
--     before they became a member?
-- Result: A 2 items, $25 · B 3 items, $40
-- -----------------------------------------------------
SELECT s.customer_id,
       COUNT(*)     AS total_items,
       SUM(m.price) AS amount_spent
FROM sales s
JOIN members mb ON s.customer_id = mb.customer_id
JOIN menu m     ON s.product_id  = m.product_id
WHERE s.order_date < mb.join_date
GROUP BY s.customer_id
ORDER BY s.customer_id;

-- -----------------------------------------------------
-- Q9. If each $1 spent equates to 10 points and sushi has a 2x points
--     multiplier, how many points would each customer have?
-- Result: A 860 · B 940 · C 360
-- -----------------------------------------------------
SELECT s.customer_id,
       SUM(CASE WHEN m.product_name = 'sushi' THEN m.price * 20
                ELSE m.price * 10
           END) AS points
FROM sales s
JOIN menu m ON s.product_id = m.product_id
GROUP BY s.customer_id
ORDER BY s.customer_id;

-- -----------------------------------------------------
-- Q10. In the first week after a customer joins the program (including
--      their join date) they earn 2x points on all items, not just sushi.
--      How many points do customer A and B have at the end of January?
-- "First week including the join date" = join_date to join_date + 6 days.
-- Result: A 1,370 · B 820   (using + 7 days would wrongly give B 940)
-- -----------------------------------------------------
SELECT s.customer_id,
       SUM(CASE
             WHEN s.order_date BETWEEN mb.join_date
                              AND DATE_ADD(mb.join_date, INTERVAL 6 DAY)
               THEN m.price * 20
             WHEN m.product_name = 'sushi' THEN m.price * 20
             ELSE m.price * 10
           END) AS january_points
FROM sales s
JOIN members mb ON s.customer_id = mb.customer_id
JOIN menu m     ON s.product_id  = m.product_id
WHERE s.order_date <= '2021-01-31'
GROUP BY s.customer_id
ORDER BY s.customer_id;

-- =====================================================
-- BONUS 1. Join All The Things
-- One table the team can read without SQL, with a member flag (Y/N).
-- LEFT JOIN keeps customer C, who is not a member.
-- =====================================================
SELECT s.customer_id,
       s.order_date,
       m.product_name,
       m.price,
       CASE WHEN mb.join_date IS NOT NULL
             AND s.order_date >= mb.join_date THEN 'Y'
            ELSE 'N'
       END AS member
FROM sales s
JOIN menu m          ON s.product_id  = m.product_id
LEFT JOIN members mb ON s.customer_id = mb.customer_id
ORDER BY s.customer_id, s.order_date, m.product_name;

-- =====================================================
-- BONUS 2. Rank All The Things
-- Rank member purchases only; non-member rows get NULL.
-- Partitioning by member restarts the count at the join date.
-- Result: A 1, 2, 3, 3 · B 1, 2, 3
-- =====================================================
WITH joined AS (
  SELECT s.customer_id,
         s.order_date,
         m.product_name,
         m.price,
         CASE WHEN mb.join_date IS NOT NULL
               AND s.order_date >= mb.join_date THEN 'Y'
              ELSE 'N'
         END AS member
  FROM sales s
  JOIN menu m          ON s.product_id  = m.product_id
  LEFT JOIN members mb ON s.customer_id = mb.customer_id
)
SELECT *,
       CASE WHEN member = 'N' THEN NULL
            ELSE DENSE_RANK() OVER (PARTITION BY customer_id, member
                                    ORDER BY order_date)
       END AS ranking
FROM joined
ORDER BY customer_id, order_date, product_name;

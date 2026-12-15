-- =====================================================================
-- 8 Week SQL Challenge — Case Study #3: Foodie-Fi
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions, recursive CTE)
-- Setup:     load the Foodie-Fi data (plans, subscriptions) from the
--            case study page into a schema called foodie_fi, then run this file.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-3/
-- =====================================================================
USE foodie_fi;


-- A. CUSTOMER JOURNEY
-- Based off the 8 sample customers provided in the sample from the
-- subscriptions table, write a brief description about each customer's
-- onboarding journey.
SELECT s.customer_id,
       p.plan_name,
       p.price,
       s.start_date,
       DATEDIFF(s.start_date,
                MIN(s.start_date) OVER (PARTITION BY s.customer_id)) AS days_since_joining
FROM subscriptions s
JOIN plans p ON s.plan_id = p.plan_id
WHERE s.customer_id IN (1, 2, 11, 13, 15, 16, 18, 19)
ORDER BY s.customer_id, s.start_date;

-- B1. How many customers has Foodie-Fi ever had?
SELECT COUNT(DISTINCT customer_id) AS total_customers
FROM subscriptions;

-- B2. What is the monthly distribution of trial plan start_date values for
--     our dataset - use the start of the month as the group by value
SELECT DATE_SUB(start_date, INTERVAL DAY(start_date) - 1 DAY) AS month_start,
       COUNT(*) AS trial_starts
FROM subscriptions
WHERE plan_id = 0
GROUP BY month_start
ORDER BY month_start;

-- B3. What plan start_date values occur after the year 2020 for our
--     dataset? Show the breakdown by count of events for each plan_name
-- LEFT JOIN from plans so a plan with no 2021 events still shows 0.

SELECT p.plan_id,
       p.plan_name,
       COUNT(s.customer_id) AS events_after_2020
FROM plans p
LEFT JOIN subscriptions s
       ON p.plan_id = s.plan_id
      AND s.start_date >= '2021-01-01'
GROUP BY p.plan_id, p.plan_name
ORDER BY p.plan_id;

-- B4. What is the customer count and percentage of customers who have
--     churned rounded to 1 decimal place?
SELECT COUNT(DISTINCT CASE WHEN plan_id = 4 THEN customer_id END) AS churned_customers,
       ROUND(100 * COUNT(DISTINCT CASE WHEN plan_id = 4 THEN customer_id END)
                 / COUNT(DISTINCT customer_id), 1) AS churn_pct
FROM subscriptions;

-- B5. How many customers have churned straight after their initial free
--     trial - what percentage is this rounded to the nearest whole number?
WITH ranked AS (
  SELECT customer_id,
         plan_id,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY start_date) AS step
  FROM subscriptions
)
SELECT COUNT(*) AS churned_after_trial,
       ROUND(100 * COUNT(*) / (SELECT COUNT(DISTINCT customer_id) FROM subscriptions), 0)
         AS churned_after_trial_pct
FROM ranked
WHERE step = 2
  AND plan_id = 4;
  
-- B6. What is the number and percentage of customer plans after their
--     initial free trial?
WITH next_plan AS (
  SELECT customer_id,
         plan_id,
         LEAD(plan_id) OVER (PARTITION BY customer_id ORDER BY start_date) AS plan_after
  FROM subscriptions
)
SELECT p.plan_name AS plan_after_trial,
       COUNT(*)    AS customers,
       ROUND(100 * COUNT(*) / (SELECT COUNT(DISTINCT customer_id) FROM subscriptions), 1)
         AS pct
FROM next_plan n
JOIN plans p ON n.plan_after = p.plan_id
WHERE n.plan_id = 0
GROUP BY p.plan_id, p.plan_name
ORDER BY p.plan_id;

-- B7. What is the customer count and percentage breakdown of all
--     5 plan_name values at 2020-12-31?
-- Each customer's latest plan that had started on or before 2020-12-31.
WITH plan_at_year_end AS (
  SELECT customer_id,
         plan_id,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY start_date DESC) AS rn
  FROM subscriptions
  WHERE start_date <= '2020-12-31'
)
SELECT p.plan_id,
       p.plan_name,
       COUNT(y.customer_id) AS customers,
       ROUND(100 * COUNT(y.customer_id)
                 / (SELECT COUNT(*) FROM plan_at_year_end WHERE rn = 1), 1) AS pct
FROM plans p
LEFT JOIN plan_at_year_end y
       ON p.plan_id = y.plan_id
      AND y.rn = 1
GROUP BY p.plan_id, p.plan_name
ORDER BY p.plan_id;

-- B8. How many customers have upgraded to an annual plan in 2020?
SELECT COUNT(DISTINCT customer_id) AS annual_upgrades_2020
FROM subscriptions
WHERE plan_id = 3
  AND start_date BETWEEN '2020-01-01' AND '2020-12-31';
  
  
-- B9. How many days on average does it take for a customer to an annual
--     plan from the day they join Foodie-Fi?
WITH join_date AS (
  SELECT customer_id, MIN(start_date) AS joined
  FROM subscriptions
  GROUP BY customer_id
),
annual_date AS (
  SELECT customer_id, start_date AS annual_start
  FROM subscriptions
  WHERE plan_id = 3
)
SELECT COUNT(*)                                              AS annual_customers,
       ROUND(AVG(DATEDIFF(a.annual_start, j.joined)), 0)     AS avg_days_to_annual
FROM annual_date a
JOIN join_date j ON a.customer_id = j.customer_id;

-- B10. Can you further breakdown this average value into 30 day periods
--      (i.e. 0-30 days, 31-60 days etc)
WITH join_date AS (
  SELECT customer_id, MIN(start_date) AS joined
  FROM subscriptions
  GROUP BY customer_id
),
days_to_annual AS (
  SELECT DATEDIFF(s.start_date, j.joined) AS days
  FROM subscriptions s
  JOIN join_date j ON s.customer_id = j.customer_id
  WHERE s.plan_id = 3
),
bucketed AS (
  SELECT CASE WHEN days <= 30 THEN 0
              ELSE FLOOR((days - 1) / 30) END AS bucket,
         days
  FROM days_to_annual
)
SELECT CASE WHEN bucket = 0 THEN '0-30 days'
            ELSE CONCAT(bucket * 30 + 1, '-', bucket * 30 + 30, ' days') END AS period,
       COUNT(*)              AS customers,
       ROUND(AVG(days), 0)   AS avg_days_in_period
FROM bucketed
GROUP BY bucket
ORDER BY bucket;

-- B11. How many customers downgraded from a pro monthly to a basic monthly
--      plan in 2020?
WITH next_plan AS (
  SELECT customer_id,
         plan_id,
         LEAD(plan_id)    OVER (PARTITION BY customer_id ORDER BY start_date) AS plan_after,
         LEAD(start_date) OVER (PARTITION BY customer_id ORDER BY start_date) AS date_after
  FROM subscriptions
)
SELECT COUNT(*) AS pro_to_basic_downgrades_2020
FROM next_plan
WHERE plan_id = 2
  AND plan_after = 1
  AND date_after BETWEEN '2020-01-01' AND '2020-12-31';


-- C. CHALLENGE PAYMENT QUESTION
-- Create a payments table for 2020 with the amounts paid by each customer:
--   * monthly payments occur on the same day of month as the original
--     start_date of any monthly paid plan
--   * upgrades from basic to monthly or pro plans are reduced by the
--     current paid amount in that month and start immediately
--   * upgrades from pro monthly to pro annual are paid at the end of the
--     current billing period and also start at the end of the month period
--   * once a customer churns they will no longer make payments
DROP TABLE IF EXISTS payments_2020;
CREATE TABLE payments_2020 (
  customer_id   INT,
  plan_id       INT,
  plan_name     VARCHAR(13),
  payment_date  DATE,
  amount        DECIMAL(6,2),
  payment_order INT
);

INSERT INTO payments_2020
  (customer_id, plan_id, plan_name, payment_date, amount, payment_order)
WITH RECURSIVE plan_periods AS (
  -- each plan with the plan before and after it
  SELECT s.customer_id,
         s.plan_id,
         p.plan_name,
         p.price,
         s.start_date,
         LAG(s.plan_id)     OVER w AS prev_plan,
         LAG(s.start_date)  OVER w AS prev_start,
         LEAD(s.start_date) OVER w AS next_start
  FROM subscriptions s
  JOIN plans p ON s.plan_id = p.plan_id
  WINDOW w AS (PARTITION BY s.customer_id ORDER BY s.start_date)
),
monthly_payments AS (
  -- first payment of a basic or pro monthly plan, on its start_date
  SELECT customer_id, plan_id, plan_name, price, start_date, prev_plan,
         next_start, 0 AS n, start_date AS payment_date
  FROM plan_periods
  WHERE plan_id IN (1, 2)
    AND start_date <= '2020-12-31'
    AND (next_start IS NULL OR start_date < next_start)
  UNION ALL
  -- then the same day every following month, until the plan changes,
  -- the customer churns, or 2020 ends
  SELECT customer_id, plan_id, plan_name, price, start_date, prev_plan,
         next_start, n + 1, DATE_ADD(start_date, INTERVAL n + 1 MONTH)
  FROM monthly_payments
  WHERE DATE_ADD(start_date, INTERVAL n + 1 MONTH) <= '2020-12-31'
    AND (next_start IS NULL OR DATE_ADD(start_date, INTERVAL n + 1 MONTH) < next_start)
),
annual_payments AS (
  SELECT customer_id,
         plan_id,
         plan_name,
         -- pro monthly -> annual: paid at the end of the current pro monthly
         -- billing period (next monthly payment date on/after the change)
         CASE WHEN prev_plan = 2 THEN
                CASE WHEN DATE_ADD(prev_start, INTERVAL TIMESTAMPDIFF(MONTH, prev_start, start_date) MONTH) >= start_date
                     THEN DATE_ADD(prev_start, INTERVAL TIMESTAMPDIFF(MONTH, prev_start, start_date) MONTH)
                     ELSE DATE_ADD(prev_start, INTERVAL TIMESTAMPDIFF(MONTH, prev_start, start_date) + 1 MONTH)
                END
              ELSE start_date                 -- from trial or basic: starts immediately
         END AS payment_date,
         -- basic -> annual: reduced by the basic amount already paid this month
         CASE WHEN prev_plan = 1 THEN price - 9.90 ELSE price END AS amount
  FROM plan_periods
  WHERE plan_id = 3
),
all_payments AS (
  SELECT customer_id,
         plan_id,
         plan_name,
         payment_date,
         -- basic -> pro monthly: first pro payment reduced by the basic amount
         CASE WHEN plan_id = 2 AND n = 0 AND prev_plan = 1 THEN price - 9.90
              ELSE price END AS amount
  FROM monthly_payments
  UNION ALL
  SELECT customer_id, plan_id, plan_name, payment_date, amount
  FROM annual_payments
  WHERE payment_date <= '2020-12-31'
)
SELECT customer_id,
       plan_id,
       plan_name,
       payment_date,
       CAST(amount AS DECIMAL(6,2)) AS amount,
       ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY payment_date) AS payment_order
FROM all_payments;

-- Check against the example customers in the brief
SELECT *
FROM payments_2020
WHERE customer_id IN (1, 2, 13, 15, 16, 18, 19)
ORDER BY customer_id, payment_order;

-- Summary: total 2020 revenue by plan
SELECT plan_name,
       COUNT(*)    AS payments,
       SUM(amount) AS revenue_2020
FROM payments_2020
GROUP BY plan_id, plan_name
ORDER BY plan_id;


-- D. OUTSIDE THE BOX QUESTIONS (written answers)
-- D1. How would you calculate the rate of growth for Foodie-Fi?
--   Month-over-month growth in paying customers and in revenue:
--   growth % = (this month - last month) / last month * 100.
--   Example query: monthly revenue growth from the payments table.
WITH monthly_revenue AS (
  SELECT DATE_FORMAT(payment_date, '%Y-%m') AS month,
         SUM(amount)                         AS revenue
  FROM payments_2020
  GROUP BY month
)
SELECT month,
       revenue,
       ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY month))
                 / LAG(revenue) OVER (ORDER BY month), 1) AS revenue_growth_pct
FROM monthly_revenue
ORDER BY month;

-- D2-D5 are written answers: see README.md.

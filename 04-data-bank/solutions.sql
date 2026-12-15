-- =====================================================================
-- 8 Week SQL Challenge — Case Study #4: Data Bank
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions, recursive CTEs)
-- Setup:     load the Data Bank data (regions, customer_nodes,
--            customer_transactions) into a schema called data_bank,
--            then run this whole file. Helper tables are dropped at the end.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-4/
-- =====================================================================
USE data_bank;


-- A. CUSTOMER NODES EXPLORATION
-- A1. How many unique nodes are there on the Data Bank system?
-- node_id repeats in every region (1-5), so a node is a region + node pair.
SELECT COUNT(DISTINCT node_id)                   AS unique_node_ids,
       COUNT(DISTINCT region_id, node_id)        AS unique_nodes_across_regions
FROM customer_nodes;
-- A2. What is the number of nodes per region?
SELECT r.region_id,
       r.region_name,
       COUNT(DISTINCT cn.node_id) AS nodes
FROM customer_nodes cn
JOIN regions r ON cn.region_id = r.region_id
GROUP BY r.region_id, r.region_name
ORDER BY r.region_id;

-- A3. How many customers are allocated to each region?
SELECT r.region_id,
       r.region_name,
       COUNT(DISTINCT cn.customer_id) AS customers
FROM customer_nodes cn
JOIN regions r ON cn.region_id = r.region_id
GROUP BY r.region_id, r.region_name
ORDER BY customers DESC;

-- Helper: one row per real stay on a node. Consecutive records on the same
-- node are merged (gaps-and-islands), and stays still open on 9999-12-31
-- are dropped.
DROP TABLE IF EXISTS helper_node_stays;
CREATE TABLE helper_node_stays AS
WITH flagged AS (
  SELECT customer_id, region_id, node_id, start_date, end_date,
         CASE WHEN node_id = LAG(node_id) OVER (PARTITION BY customer_id ORDER BY start_date)
              THEN 0 ELSE 1 END AS new_stay
  FROM customer_nodes
),
numbered AS (
  SELECT *,
         SUM(new_stay) OVER (PARTITION BY customer_id ORDER BY start_date) AS stay_no
  FROM flagged
)
SELECT customer_id,
       MIN(region_id)                          AS region_id,
       node_id,
       MIN(start_date)                         AS stay_start,
       MAX(end_date)                           AS stay_end,
       SUM(DATEDIFF(end_date, start_date))     AS days_on_node
FROM numbered
GROUP BY customer_id, node_id, stay_no
HAVING MAX(end_date) <> '9999-12-31';

-- A4. How many days on average are customers reallocated to a different node?
SELECT
  (SELECT ROUND(AVG(DATEDIFF(end_date, start_date)), 1)
   FROM customer_nodes
   WHERE end_date <> '9999-12-31')                 AS avg_days_per_node_record,
  (SELECT ROUND(AVG(days_on_node), 1)
   FROM helper_node_stays)                                AS avg_days_before_moving_to_different_node;
-- The first column is the common answer (14.6 days). The second is the
-- true answer to "reallocated to a DIFFERENT node" (17.7 days).

-- A5. What is the median, 80th and 95th percentile for this same
--     reallocation days metric for each region?
-- MySQL 8 has no PERCENTILE_CONT, so this uses the nearest-rank method.
WITH ranked AS (
  SELECT r.region_name,
         s.days_on_node,
         ROW_NUMBER() OVER (PARTITION BY s.region_id ORDER BY s.days_on_node) AS rn,
         COUNT(*)     OVER (PARTITION BY s.region_id)                         AS n
  FROM helper_node_stays s
  JOIN regions r ON s.region_id = r.region_id
)
SELECT region_name,
       MAX(CASE WHEN rn = CEIL(0.50 * n) THEN days_on_node END) AS median_days,
       MAX(CASE WHEN rn = CEIL(0.80 * n) THEN days_on_node END) AS p80_days,
       MAX(CASE WHEN rn = CEIL(0.95 * n) THEN days_on_node END) AS p95_days
FROM ranked
GROUP BY region_name
ORDER BY region_name;


-- B. CUSTOMER TRANSACTIONS
-- B1. What is the unique count and total amount for each transaction type?
SELECT txn_type,
       COUNT(*)                    AS transactions,
       COUNT(DISTINCT customer_id) AS customers,
       SUM(txn_amount)             AS total_amount
FROM customer_transactions
GROUP BY txn_type
ORDER BY txn_type;

-- B2. What is the average total historical deposit counts and amounts for
--     all customers?
WITH customer_deposits AS (
  SELECT customer_id,
         COUNT(*)        AS deposit_count,
         SUM(txn_amount) AS deposit_total
  FROM customer_transactions
  WHERE txn_type = 'deposit'
  GROUP BY customer_id
)
SELECT ROUND(AVG(deposit_count), 1) AS avg_deposit_count,
       ROUND(AVG(deposit_total), 2) AS avg_deposit_amount
FROM customer_deposits;
-- B3. For each month - how many Data Bank customers make more than 1 deposit
--     and either 1 purchase or 1 withdrawal in a single month?
WITH monthly_activity AS (
  SELECT customer_id,
         DATE_FORMAT(txn_date, '%Y-%m') AS month,
         SUM(txn_type = 'deposit')    AS deposits,
         SUM(txn_type = 'purchase')   AS purchases,
         SUM(txn_type = 'withdrawal') AS withdrawals
  FROM customer_transactions
  GROUP BY customer_id, month
)
SELECT month,
       COUNT(*) AS customers
FROM monthly_activity
WHERE deposits > 1
  AND (purchases >= 1 OR withdrawals >= 1)
GROUP BY month
ORDER BY month;
-- Helper: every customer x every month, with the net change and the
-- closing balance (months with no transactions carry the balance forward).
DROP TABLE IF EXISTS helper_monthly_balances;
CREATE TABLE helper_monthly_balances AS
WITH RECURSIVE months AS (
  SELECT LAST_DAY('2020-01-01') AS month_end
  UNION ALL
  SELECT LAST_DAY(DATE_ADD(month_end, INTERVAL 1 DAY))
  FROM months
  WHERE month_end < (SELECT LAST_DAY(MAX(txn_date)) FROM customer_transactions)
),
customers AS (
  SELECT DISTINCT customer_id FROM customer_transactions
),
net_change AS (
  SELECT customer_id,
         LAST_DAY(txn_date) AS month_end,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END) AS net_change
  FROM customer_transactions
  GROUP BY customer_id, LAST_DAY(txn_date)
)
SELECT c.customer_id,
       m.month_end,
       COALESCE(n.net_change, 0) AS net_change,
       SUM(COALESCE(n.net_change, 0)) OVER (PARTITION BY c.customer_id
                                            ORDER BY m.month_end) AS closing_balance
FROM customers c
CROSS JOIN months m
LEFT JOIN net_change n
       ON c.customer_id = n.customer_id
      AND m.month_end   = n.month_end;

-- B4. What is the closing balance for each customer at the end of the month?
SELECT customer_id,
       month_end,
       net_change,
       closing_balance
FROM helper_monthly_balances
ORDER BY customer_id, month_end;

-- B5. What is the percentage of customers who increase their closing
--     balance by more than 5%?
-- (a) First month vs last month: closing balance at the end of January
--     compared with the end of April. Customers whose January balance is
--     0 or negative have no meaningful % change, so they count as "no".
WITH first_last AS (
  SELECT customer_id,
         MAX(CASE WHEN month_end = '2020-01-31' THEN closing_balance END) AS jan_balance,
         MAX(CASE WHEN month_end = '2020-04-30' THEN closing_balance END) AS apr_balance
  FROM helper_monthly_balances
  GROUP BY customer_id
)
SELECT COUNT(*) AS customers,
       SUM(jan_balance > 0 AND apr_balance > jan_balance * 1.05) AS increased_over_5pct,
       ROUND(100 * SUM(jan_balance > 0 AND apr_balance > jan_balance * 1.05) / COUNT(*), 1)
         AS pct_customers
FROM first_last;

-- (b) Month on month: share of customers whose closing balance grew by more
--     than 5% compared with the previous month (positive previous balance).
WITH mom AS (
  SELECT customer_id,
         month_end,
         closing_balance,
         LAG(closing_balance) OVER (PARTITION BY customer_id ORDER BY month_end) AS prev_balance
  FROM helper_monthly_balances
)
SELECT month_end,
       ROUND(100 * SUM(prev_balance > 0 AND closing_balance > prev_balance * 1.05)
                 / COUNT(*), 1) AS pct_customers_up_over_5pct
FROM mom
WHERE prev_balance IS NOT NULL
GROUP BY month_end
ORDER BY month_end;


-- C-i. Running customer balance that includes the impact of each transaction
--      (same-day transactions are ordered deposit first, then by amount)
WITH running_balances AS (
  SELECT customer_id,
         txn_date,
         txn_type,
         txn_amount,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END)
           OVER (PARTITION BY customer_id
                 ORDER BY txn_date, (txn_type <> 'deposit'), txn_amount
                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_balance
  FROM customer_transactions
)
SELECT *
FROM running_balances
ORDER BY customer_id, txn_date;

-- C-ii. Customer balance at the end of each month
WITH RECURSIVE months AS (
  SELECT LAST_DAY('2020-01-01') AS month_end
  UNION ALL
  SELECT LAST_DAY(DATE_ADD(month_end, INTERVAL 1 DAY))
  FROM months
  WHERE month_end < '2020-04-30'
),
customers AS (
  SELECT DISTINCT customer_id FROM customer_transactions
),
net_change AS (
  SELECT customer_id,
         LAST_DAY(txn_date) AS month_end,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END) AS net_change
  FROM customer_transactions
  GROUP BY customer_id, LAST_DAY(txn_date)
),
monthly_balances AS (
  -- every customer x every month; months with no transactions carry the
  -- balance forward
  SELECT c.customer_id,
         m.month_end,
         COALESCE(n.net_change, 0) AS net_change,
         SUM(COALESCE(n.net_change, 0)) OVER (PARTITION BY c.customer_id
                                              ORDER BY m.month_end) AS closing_balance
  FROM customers c
  CROSS JOIN months m
  LEFT JOIN net_change n
         ON c.customer_id = n.customer_id
        AND m.month_end   = n.month_end
)
SELECT customer_id, month_end, closing_balance
FROM monthly_balances
ORDER BY customer_id, month_end;

-- C-iii. Minimum, average and maximum values of the running balance for
--        each customer
WITH running_balances AS (
  SELECT customer_id,
         txn_date,
         txn_type,
         txn_amount,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END)
           OVER (PARTITION BY customer_id
                 ORDER BY txn_date, (txn_type <> 'deposit'), txn_amount
                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_balance
  FROM customer_transactions
)
SELECT customer_id,
       MIN(running_balance)           AS min_balance,
       ROUND(AVG(running_balance), 1) AS avg_balance,
       MAX(running_balance)           AS max_balance
FROM running_balances
GROUP BY customer_id
ORDER BY customer_id;

-- C. Using all of the data available - how much data would have been
--    required for each option on a monthly basis?
--   Option 1: end-of-previous-month balance
--   Option 2: average balance over the previous 30 days
--   Option 3: real-time - provision for each customer's highest balance
--             during the month (the peak the system must be able to hold)
WITH RECURSIVE days AS (
  SELECT DATE('2020-01-01') AS day
  UNION ALL
  SELECT DATE_ADD(day, INTERVAL 1 DAY) FROM days WHERE day < '2020-04-30'
),
customers AS (
  SELECT DISTINCT customer_id FROM customer_transactions
),
daily_change AS (
  SELECT customer_id,
         txn_date,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END) AS change_amt
  FROM customer_transactions
  GROUP BY customer_id, txn_date
),
daily_balances AS (
  -- balance of every customer at the end of every day
  SELECT c.customer_id,
         d.day,
         SUM(COALESCE(dc.change_amt, 0)) OVER (PARTITION BY c.customer_id ORDER BY d.day) AS balance
  FROM customers c
  CROSS JOIN days d
  LEFT JOIN daily_change dc
         ON c.customer_id = dc.customer_id
        AND d.day         = dc.txn_date
),
month_list AS (
  SELECT DISTINCT LAST_DAY(day) AS month_end,
                  DATE_SUB(LAST_DAY(day), INTERVAL DAY(LAST_DAY(day)) - 1 DAY) AS month_start
  FROM daily_balances
),
option1 AS (
  -- balance on the last day of the previous month
  SELECT m.month_end,
         SUM(GREATEST(COALESCE(db.balance, 0), 0)) AS data_required
  FROM month_list m
  LEFT JOIN daily_balances db
         ON db.day = DATE_SUB(m.month_start, INTERVAL 1 DAY)
  GROUP BY m.month_end
),
avg30 AS (
  SELECT m.month_end,
         db.customer_id,
         AVG(db.balance) AS avg_balance
  FROM month_list m
  JOIN daily_balances db
    ON db.day BETWEEN DATE_SUB(m.month_start, INTERVAL 30 DAY)
                  AND DATE_SUB(m.month_start, INTERVAL 1 DAY)
  GROUP BY m.month_end, db.customer_id
),
option2 AS (
  SELECT month_end,
         SUM(GREATEST(avg_balance, 0)) AS data_required
  FROM avg30
  GROUP BY month_end
),
peaks AS (
  SELECT customer_id,
         LAST_DAY(day) AS month_end,
         MAX(balance)  AS peak_balance
  FROM daily_balances
  GROUP BY customer_id, LAST_DAY(day)
),
option3 AS (
  SELECT month_end,
         SUM(GREATEST(peak_balance, 0)) AS data_required
  FROM peaks
  GROUP BY month_end
)
SELECT DATE_FORMAT(m.month_end, '%Y-%m')       AS month,
       COALESCE(o1.data_required, 0)           AS option1_prev_month_end,
       ROUND(COALESCE(o2.data_required, 0), 0) AS option2_avg_prev_30_days,
       o3.data_required                        AS option3_real_time_peak
FROM month_list m
LEFT JOIN option1 o1 ON m.month_end = o1.month_end
LEFT JOIN option2 o2 ON m.month_end = o2.month_end
LEFT JOIN option3 o3 ON m.month_end = o3.month_end
ORDER BY m.month_end;
-- January shows 0 for Options 1 and 2 because there is no earlier month
-- or earlier 30 days of history to base the allocation on.


-- D1. Simple (non-compounding) interest: each day earns interest on that
--     day's balance only. Data required each month = month-end balance
--     + all interest earned so far.
-- Self-contained: builds the daily balances itself, no helper tables needed.
WITH RECURSIVE days AS (
  SELECT DATE('2020-01-01') AS day
  UNION ALL
  SELECT DATE_ADD(day, INTERVAL 1 DAY) FROM days WHERE day < '2020-04-30'
),
customers AS (
  SELECT DISTINCT customer_id FROM customer_transactions
),
daily_change AS (
  SELECT customer_id,
         txn_date,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END) AS change_amt
  FROM customer_transactions
  GROUP BY customer_id, txn_date
),
daily_balances AS (
  SELECT c.customer_id,
         d.day,
         SUM(COALESCE(dc.change_amt, 0)) OVER (PARTITION BY c.customer_id ORDER BY d.day) AS balance
  FROM customers c
  CROSS JOIN days d
  LEFT JOIN daily_change dc
         ON c.customer_id = dc.customer_id
        AND d.day         = dc.txn_date
),
customer_month AS (
  SELECT customer_id,
         LAST_DAY(day) AS month_end,
         SUM(GREATEST(balance, 0) * 0.06 / 365)                AS interest_in_month,
         MAX(CASE WHEN day = LAST_DAY(day) THEN balance END)   AS month_end_balance
  FROM daily_balances
  GROUP BY customer_id, LAST_DAY(day)
),
with_cumulative AS (
  SELECT *,
         SUM(interest_in_month) OVER (PARTITION BY customer_id ORDER BY month_end) AS interest_to_date
  FROM customer_month
)
SELECT DATE_FORMAT(month_end, '%Y-%m')                           AS month,
       ROUND(SUM(interest_in_month), 2)                          AS interest_data_earned,
       ROUND(SUM(GREATEST(month_end_balance, 0) + interest_to_date), 0)
                                                                 AS data_required_simple_interest
FROM with_cumulative
GROUP BY month_end
ORDER BY month_end;

-- D2. Daily compounding interest: each day's interest is also earned on the
--     interest already added. Built day by day with a recursive CTE.
-- Self-contained: builds the daily balances itself, no helper tables needed.
WITH RECURSIVE days AS (
  SELECT DATE('2020-01-01') AS day
  UNION ALL
  SELECT DATE_ADD(day, INTERVAL 1 DAY) FROM days WHERE day < '2020-04-30'
),
customers AS (
  SELECT DISTINCT customer_id FROM customer_transactions
),
daily_change AS (
  SELECT customer_id,
         txn_date,
         SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END) AS change_amt
  FROM customer_transactions
  GROUP BY customer_id, txn_date
),
daily_balances AS (
  SELECT c.customer_id,
         d.day,
         DATEDIFF(d.day, '2020-01-01') AS day_no,
         SUM(COALESCE(dc.change_amt, 0)) OVER (PARTITION BY c.customer_id ORDER BY d.day) AS balance
  FROM customers c
  CROSS JOIN days d
  LEFT JOIN daily_change dc
         ON c.customer_id = dc.customer_id
        AND d.day         = dc.txn_date
),
compounding AS (
  SELECT customer_id,
         day_no,
         day,
         balance,
         CAST(GREATEST(balance, 0) * 0.06 / 365 AS DECIMAL(14,6)) AS accrued
  FROM daily_balances
  WHERE day_no = 0
  UNION ALL
  SELECT d.customer_id,
         d.day_no,
         d.day,
         d.balance,
         CAST(c.accrued
              + CASE WHEN d.balance + c.accrued > 0
                     THEN (d.balance + c.accrued) * 0.06 / 365 ELSE 0 END
              AS DECIMAL(14,6))
  FROM compounding c
  JOIN daily_balances d
    ON d.customer_id = c.customer_id
   AND d.day_no      = c.day_no + 1
)
SELECT DATE_FORMAT(day, '%Y-%m')                     AS month,
       ROUND(SUM(accrued), 2)                        AS interest_data_to_date,
       ROUND(SUM(GREATEST(balance, 0) + accrued), 0) AS data_required_compound_interest
FROM compounding
WHERE day = LAST_DAY(day)
GROUP BY day
ORDER BY day;


-- EXTENSION REQUEST (headline insights for the presentation)
-- =====================================================================
-- Security (from Section A):
--   * Customers are moved to a different node about every 2-3 weeks
--     (on average 17.7 days), so no account stays in one place for long.
--   * Money and data are spread over 25 nodes in 5 regions.
--   * Half of all moves happen within 17-18 days, and 95% within
--     36-42 days, in every region.
-- Data provisioning (from Sections C and D):
--   * Option 1 (previous month-end) is simplest and cheapest but lags
--     behind deposits.
--   * Option 2 (30-day average) smooths out spikes and stays close to
--     Option 1.
--   * Option 3 (real-time peak) needs the most storage, because it must
--     cover every customer's highest balance in the month.
--   * Adding 6% interest as data adds about 1.7% extra storage by April
--     (about $4,600 of interest data). Daily compounding adds only about
--     $32 more than simple interest over the 4 months.


-- =====================================================================
-- CLEAN UP: remove the helper tables so data_bank is left unchanged
-- =====================================================================
DROP TABLE IF EXISTS helper_node_stays;
DROP TABLE IF EXISTS helper_monthly_balances;
DROP TABLE IF EXISTS helper_running_balances;
DROP TABLE IF EXISTS helper_daily_balances;
DROP TABLE IF EXISTS helper_daily_numbered;

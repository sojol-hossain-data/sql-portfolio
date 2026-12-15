# 🏦 Case Study #4 — Data Bank

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-4/).

🧠 [`solutions.sql`](solutions.sql): every query for sections A–D plus the extension insights. The `regions`, `customer_nodes` and `customer_transactions` data is on the [case study page](https://8weeksqlchallenge.com/case-study-4/).

## 🧾 The business problem
Data Bank is a digital-only "neo-bank" that also gives customers cloud data storage linked to their account balance. Customers are moved between secure nodes around the world for security. Management wants to understand customer movement and transactions, and to forecast **how much data storage to provision** under three different allocation options.

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `regions` | 5 | Australia, America, Africa, Asia, Europe |
| `customer_nodes` | 3,500 | Which node each customer sat on, and when (`start_date`, `end_date`) |
| `customer_transactions` | 5,868 | Deposits, purchases and withdrawals for 500 customers, Jan–Apr 2020 |

---

## 🅰️ A. Customer nodes exploration
| # | Question | Answer |
|---|---|---|
| A1 | Unique nodes | **5** node IDs, repeated in each region, so **25** physical nodes |
| A2 | Nodes per region | **5** in every region |
| A3 | Customers per region | Australia **110** · America **105** · Africa **102** · Asia **95** · Europe **88** |
| A4 | Average days before reallocation | **14.6 days** per node record (the usual answer) · **17.7 days** before moving to a *different* node |
| A5 | Median / 80th / 95th percentile days | see the table below |

| Region | Median | 80th pct | 95th pct |
|---|---|---|---|
| Africa | 17 | 26 | 37 |
| America | 17 | 26 | 36 |
| Asia | 17 | 26 | 37 |
| Australia | 17 | 26 | **42** |
| Europe | 18 | 27 | 37 |

**A detail worth getting right:** a customer is sometimes "reallocated" to the same node they were already on. I used a **gaps-and-islands** pattern to merge consecutive records on the same node, so A4 and A5 measure real moves. I also excluded the open-ended `9999-12-31` end dates.

```sql
-- Gaps and islands: flag a new stay when the node changes, then number the stays
WITH flagged AS (
  SELECT customer_id, region_id, node_id, start_date, end_date,
         CASE WHEN node_id = LAG(node_id) OVER (PARTITION BY customer_id ORDER BY start_date)
              THEN 0 ELSE 1 END AS new_stay
  FROM customer_nodes
),
numbered AS (
  SELECT *, SUM(new_stay) OVER (PARTITION BY customer_id ORDER BY start_date) AS stay_no
  FROM flagged
)
SELECT customer_id, node_id, MIN(start_date) AS stay_start,
       SUM(DATEDIFF(end_date, start_date)) AS days_on_node
FROM numbered
GROUP BY customer_id, node_id, stay_no
HAVING MAX(end_date) <> '9999-12-31';
```
MySQL has no `PERCENTILE_CONT`, so A5 uses the nearest-rank method with `ROW_NUMBER()` and `COUNT() OVER`.

---

## 🅱️ B. Customer transactions
| # | Question | Answer |
|---|---|---|
| B1 | Count and total by type | Deposit **2,671** ($1,359,168) · Purchase **1,617** ($806,537) · Withdrawal **1,580** ($793,003) |
| B2 | Average deposits per customer | **5.3** deposits worth **$2,718.34** in total |
| B3 | Customers with >1 deposit and ≥1 purchase or withdrawal, by month | Jan **168** · Feb **181** · Mar **192** · Apr **70** |
| B4 | Closing balance per customer per month | 2,000 rows (500 customers × 4 months). Months with no transactions carry the balance forward |
| B5 | Customers increasing their closing balance by >5% | Jan → Apr: **117 customers (23.4%)** · month on month: Feb **25.4%**, Mar **17.0%**, Apr **9.6%** |

```sql
-- B4: every customer x every month (recursive month list), so quiet months still get a balance
WITH RECURSIVE months AS (
  SELECT LAST_DAY('2020-01-01') AS month_end
  UNION ALL
  SELECT LAST_DAY(DATE_ADD(month_end, INTERVAL 1 DAY)) FROM months
  WHERE month_end < '2020-04-30'
)
SELECT c.customer_id, m.month_end,
       SUM(COALESCE(n.net_change, 0)) OVER (PARTITION BY c.customer_id ORDER BY m.month_end) AS closing_balance
FROM (SELECT DISTINCT customer_id FROM customer_transactions) c
CROSS JOIN months m
LEFT JOIN net_change n ON c.customer_id = n.customer_id AND m.month_end = n.month_end;
```

April looks low in B3 because the data stops on 28 April.

---

## 🅲 C. Data allocation challenge
Data Bank links each customer's cloud storage to their balance. I compared three ways to provision it:

| Month | Option 1: previous month-end balance | Option 2: average of previous 30 days | Option 3: real-time (monthly peak) |
|---|---|---|---|
| Jan 2020 | 0 * | 0 * | 356,618 |
| Feb | 235,595 | 128,433 | **410,126** |
| Mar | 261,508 | 244,605 | 399,620 |
| Apr | 260,971 | 257,327 | 314,374 |

\* No earlier history exists for January, so Options 1 and 2 have nothing to base it on.

I also built the three supporting outputs the brief asks for: a **running balance after every transaction**, the **month-end balance**, and each customer's **min / average / max running balance**. Same-day transactions are ordered deposit first.

```sql
SUM(CASE WHEN txn_type = 'deposit' THEN txn_amount ELSE -txn_amount END)
  OVER (PARTITION BY customer_id
        ORDER BY txn_date, (txn_type <> 'deposit'), txn_amount
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_balance
```
Option 3 always needs the most storage, **20% to 74% more than Option 1** from February to April. It has to cover every customer's highest balance in the month.

---

## 🅳 D. Extra challenge: 6% annual interest paid as data
| Month | Simple interest: data required | Daily compounding: data required | Interest to date (compounding) |
|---|---|---|---|
| Jan 2020 | 236,277 | 236,278 | $682.51 |
| Feb | 263,437 | 263,443 | $1,935.05 |
| Mar | 264,266 | 264,282 | $3,311.47 |
| Apr | 269,440 | **269,472** | **$4,614.76** |

Daily compounding is built **one day at a time with a recursive CTE**, so each day's interest also earns interest. Over four months it adds only about **$32** more than simple interest.

---

## 📣 Extension: key points for a presentation
**Security**
- Customers move to a different node every **17.7 days** on average (median 17–18 days), across 25 nodes in 5 regions.
- 95% of stays end within **36–42 days** in every region, so no account sits in one place for long.

**Data provisioning**
- **Option 1 (previous month-end)** is simple and cheap, but it lags behind new deposits.
- **Option 2 (30-day average)** smooths out spikes and ends up close to Option 1.
- **Option 3 (real-time peak)** needs the most storage, because it covers each customer's highest balance.
- **6% interest as data** adds about **1.7%** to storage by April. Compounding adds very little on top.

---

## 💡 What the data tells Data Bank
- **Customers spend more than they deposit:** purchases and withdrawals ($1.60M) exceed deposits ($1.36M), and **56.8%** of customers end April with a negative net balance.
- **Activity is steady:** about 170–190 customers a month both deposit more than once and spend.
- **Few customers grow their balance:** only **23.4%** grew their closing balance by more than 5% from January to April.
- **Storage choice is a cost decision:** real-time provisioning is the safest but costs the most. A 30-day average is a reasonable middle ground.

**Recommendation:** start with **Option 2** to keep storage costs predictable, add a buffer for peak months, and watch the share of customers with negative balances.

## 🧠 SQL techniques used
**Gaps and islands** · window functions (`LAG`, `ROW_NUMBER`, `COUNT() OVER`, running `SUM() OVER … ROWS BETWEEN`) · **recursive CTEs** (month lists, day lists, daily compounding) · nearest-rank percentiles · `CROSS JOIN` to fill gaps · conditional aggregation · `LAST_DAY`, `DATEDIFF`, `DATE_ADD`

## ▶️ Run it
Load the Data Bank data into a `data_bank` schema, then:
```sql
SOURCE solutions.sql;
```
Requires **MySQL 8.0+**. The helper tables are created and dropped by the script, so `data_bank` is left unchanged.

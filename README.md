# 🧮 SQL Portfolio — Md Sojol Hossain

**Data Analyst Intern · Incoming Master of Data Science student (Macquarie University, 2027) · Sydney**

This repo holds the SQL case studies I've solved, each written up for a business reader: the question, the query, the result and what it means.
I share a walkthrough of each one on [LinkedIn](https://www.linkedin.com/in/sojol-hossain-data/recent-activity/all/).

---

## 📂 Case studies

| # | Case study | Business question | SQL skills | Status |
|---|---|---|---|---|
| 01 | [**Danny's Diner**](01-dannys-diner) | Should a small restaurant expand its loyalty programme? | `JOIN` / `LEFT JOIN`, CTEs, `DENSE_RANK() OVER (PARTITION BY …)`, `CASE WHEN`, `DATE_ADD`, `GROUP_CONCAT` | ✅ Complete · [posted on LinkedIn](https://www.linkedin.com/in/sojol-hossain-data/recent-activity/all/) |
| 02 | [**Pizza Runner**](02-pizza-runner) | How can a pizza delivery business improve speed, staffing and stock? | Data cleaning (`CASE`, `TRIM`, `REPLACE`, `CAST`), CTEs, `ROW_NUMBER()`, `JSON_TABLE`, `FIND_IN_SET`, `TIMESTAMPDIFF`, `CHECK` constraints | ✅ Complete (all 28 questions) |
| 03 | [**Foodie-Fi**](03-foodie-fi) | Where do subscribers churn, and how fast is revenue growing? | Window functions (`LAG`, `LEAD`, `ROW_NUMBER`), **recursive CTE**, named `WINDOW`, conditional aggregation, date functions | ✅ Complete (A–D + payments challenge) |
| 04 | [**Data Bank**](04-data-bank) | How much cloud storage should a neo-bank provision, and how do customers move between nodes? | **Gaps and islands**, recursive CTEs (day and month lists, daily compounding), running totals, percentiles, `CROSS JOIN` gap-filling | ✅ Complete (A–D + extension) |
| 05 | [**Data Mart**](05-data-mart) | What did a switch to sustainable packaging do to sales, and who was hit hardest? | Data cleaning (`STR_TO_DATE`, `CASE` mapping, `CREATE TABLE … AS SELECT`), before/after windows with `DATE_ADD`/`DATE_SUB`, conditional aggregation, recursive CTE + gaps and islands, `UNION ALL` comparisons | ✅ Complete (sections 1–3 + impact analysis) |
| 06 | [**Clique Bait**](06-clique-bait) | Where do online shoppers drop out of the funnel, and do ads and campaigns drive sales? | Multi-table `JOIN`s, funnel analysis with conditional aggregation, `COUNT(DISTINCT …)`, `GROUP_CONCAT(… ORDER BY …)`, `CREATE TABLE … AS SELECT`, date-range joins | ✅ Complete (sections 1–3 + 5 insights) |
| 07 | [**Balanced Tree**](07-balanced-tree) | Which products, segments and categories drive a clothing brand's sales, and what goes in a monthly report? | Window functions (`RANK`, `SUM() OVER (PARTITION BY …)`), percentile interpolation, 3-way self-joins, hierarchy self-joins, CTEs, monthly reporting | ✅ Complete (all questions + bonus) |
| 08 | [**Fresh Segments**](08-fresh-segments) | Which online interests define a client's customers, and can the monthly ad metrics be trusted? | Data cleaning (`'NULL'` text, `ALTER TABLE … MODIFY`, `STR_TO_DATE`), `NOT EXISTS` anti-joins, `RANK` / `ROW_NUMBER` / `LAG`, rolling `AVG() OVER (ROWS BETWEEN …)`, `STDDEV_SAMP`, cumulative % | ✅ Complete (all 4 sections) |

## 🏁 All 8 case studies complete
I've now solved every case study in the 8 Week SQL Challenge, from basic joins in Danny's Diner to data cleaning, gaps and islands, recursive CTEs and rolling window calculations.

## ⭐ Highlights from Fresh Segments
- **Cleaned before analysing:** 1,194 rows (8.4%) had no month, and missing values were stored as the text `'NULL'`. I converted `month_year` from `'07-2018'` text to a real `DATE`.
- **Chose a data-backed cut-off:** interests seen in 6+ months cover 90.85% of interests; dropping the rest removes only 400 rows (about 3%).
- **Matched the expected output exactly** for the 3-month rolling average of the top interest, using `LAG` and `AVG() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)`.
- **Flagged a business risk:** the top average composition fell from 9.14 (Oct 2018) to about 2.7 by mid-2019.

## ⭐ Highlights from Balanced Tree
- **$1.29M revenue, 45,216 items, 2,500 transactions** in one quarter; discounts cost 12.1% of revenue.
- **Two products carry the business:** Blue Polo Shirt and Grey Fashion Jacket make up 33% of revenue.
- **Found the most common 3-product basket** with a 3-way self-join: White Tee + Grey Fashion Jacket + Teal Button Up (352 transactions).
- **Rebuilt the product table from a hierarchy** by joining it to itself, matching all 12 rows exactly.

## ⭐ Highlights from Clique Bait
- **Built a product funnel table in one query:** views → cart adds → abandoned → purchases for all 9 products.
- **Ad clicks are the strongest buying signal:** visits with an ad click convert at 88.9%, against 38.7% with no ad.
- **No campaign lifted overall conversion** (48–50% vs 52.4% with no campaign), but users who saw an ad bought about twice as often.
- **Lobster** has the best view-to-purchase rate (48.7%); **Russian Caviar** is abandoned most (26.3% of cart adds).

## ⭐ Highlights from Data Mart
- **Cleaned the data in one query:** text dates (`'26/3/18'`) became real dates, and the text value `'null'` became `unknown`.
- **Sales fell 2.14% ($152M)** in the 12 weeks after the packaging change. 2018 and 2019 were flat over the same weeks, so the drop is not seasonal.
- **Hit hardest:** Retail (−2.4%), Asia (−3.3%) and guest customers (−3.0%). Shopify grew 7.2% and Europe 4.7%.
- **Avoided a common trap:** averaging the `avg_transaction` column overstates Retail basket size by about $5; total sales ÷ total transactions is the right measure.

## ⭐ Highlights from Data Bank
- **Used gaps and islands** to merge repeat stays on the same node, so customers move to a *different* node every 17.7 days, not 14.6.
- **Modelled three storage options:** real-time provisioning needs 20–74% more storage than month-end balances.
- **Built daily compounding interest with a recursive CTE:** 6% interest adds about 1.7% to storage by April.
- **Customers spend more than they deposit:** 56.8% end April with a negative balance.

## ⭐ Highlights from Foodie-Fi
- **Built a 2020 payments table (4,446 rows) with a recursive CTE,** following real billing rules for upgrades, pro-rated amounts and churn.
- **$100,555 revenue in 2020**, with pro monthly the biggest earner (42%).
- **30.7% of customers churned,** including 9% straight after the free trial.
- **The November revenue dip (−14.4%)** came from lumpy annual payments, not lost customers, so MRR is the better growth measure.

## ⭐ Highlights from Pizza Runner
- **Cleaned messy data first:** "no value" was stored 4 different ways, and distances and times had units mixed into the numbers.
- **Revenue $138; $94.44 left** after paying runners $0.30/km. Runner pay takes about 32% of revenue.
- **Each extra pizza adds about 10 minutes** of kitchen time, and 2 of 10 orders were cancelled.
- **Spotted a data-quality issue:** one delivery implies 93.6 km/h, which isn't realistic for a city run.

## ⭐ Highlights from Danny's Diner
- **Ramen drives the business:** 8 of 15 orders.
- **Members spend more after joining:** customer A spent $25 before joining and $51 in the 2x-points week right after.
- **The tricky detail:** "the first week, including the join date" means join date + 6 days. Using + 7 gives customer B 940 points instead of the correct 820.
- **Ties matter:** the data has dates but no times, so I used `DENSE_RANK()` instead of `ROW_NUMBER()` to avoid silently dropping tied items.

## 🛠️ Tools
MySQL 8.0 · MySQL Workbench · Git & GitHub

## ▶️ How to run any case study
```sql
-- In MySQL Workbench (or the mysql CLI):
SOURCE 01-dannys-diner/schema.sql;     -- creates the tables and sample data
SOURCE 01-dannys-diner/solutions.sql;  -- runs every answer
```
Each folder contains:
```
README.md      → the problem, answers, insights and recommendation
schema.sql     → tables and sample data
solutions.sql  → one commented query per question
```

## 📫 Contact
[LinkedIn](https://www.linkedin.com/in/sojol-hossain-data/)

---
<sub>Case studies and datasets are from the [8 Week SQL Challenge](https://8weeksqlchallenge.com/) by Danny Ma. The solutions and write-ups are my own.</sub>

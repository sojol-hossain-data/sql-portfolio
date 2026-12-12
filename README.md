# 🧮 SQL Portfolio — Md Sojol Hossain

**Data Analyst Intern · Incoming Master of Data Science student (Macquarie University, 2027) · Sydney**

This repo holds the SQL case studies I've solved, each written up for a business reader: the question, the query, the result and what it means.
I share a walkthrough of each one on [LinkedIn](https://www.linkedin.com/in/sojol-hossain-data/recent-activity/all/).

---

## 📂 Case studies

| # | Case study | Business question | SQL skills | Status |
|---|---|---|---|---|
| 01 | [**Danny's Diner**](01-dannys-diner) | Should a small restaurant expand its loyalty programme? | `JOIN` / `LEFT JOIN`, CTEs, `DENSE_RANK() OVER (PARTITION BY …)`, `CASE WHEN`, `DATE_ADD`, `GROUP_CONCAT` | ✅ Complete · [posted on LinkedIn](https://www.linkedin.com/in/sojol-hossain-data/recent-activity/all/) |
| 02 | [**Pizza Runner**](02-pizza-runner) | Delivery operations, runner performance, data cleaning | Data cleaning, `JOIN`s, CTEs, date/time functions | 🟡 In progress (Dec 2026) |
| 03 | Foodie-Fi | Subscription plans and churn | | ⬜ Planned |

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

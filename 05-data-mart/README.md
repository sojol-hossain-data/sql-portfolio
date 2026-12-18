# 🛒 Case Study #5 — Data Mart

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-5/).

🧠 [`solutions.sql`](solutions.sql): every query for sections 1–3 plus the "most impacted areas" analysis. The `weekly_sales` data (17,117 rows) is on the [case study page](https://8weeksqlchallenge.com/case-study-5/).

## 🧾 The business problem
Data Mart is an online supermarket that sells fresh produce in several regions. In **June 2020** it switched every product to **sustainable packaging**. Danny wants to know:
- What was the measurable impact of the change on sales?
- Which platform, region, segment and customer types were hit hardest?
- How should future sustainability changes be rolled out to protect sales?

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `weekly_sales` | 17,117 | Weekly sales and transactions by region, platform (Retail / Shopify), segment and customer type, from 2018-03-26 to 2020-08-31 (72 weeks) |

**Data quirks I found first:**
- `week_date` is text in `d/m/yy` format (`'26/3/18'`), so it has to be converted with `STR_TO_DATE`.
- Missing segments are stored as the **text** `'null'`, not a real `NULL`, so `IS NULL` would miss them.
- Every `week_date` is a **Monday**.

---

## 1️⃣ Data cleansing
One `CREATE TABLE … AS SELECT` builds `clean_weekly_sales`. The raw table is never changed.

```sql
CREATE TABLE clean_weekly_sales AS
SELECT week_date,
       CEIL(DAYOFYEAR(week_date) / 7)  AS week_number,   -- 1–7 Jan = week 1
       MONTH(week_date)                AS month_number,
       YEAR(week_date)                 AS calendar_year,
       region, platform,
       CASE WHEN segment = 'null' THEN 'unknown' ELSE segment END AS segment,
       CASE WHEN RIGHT(segment, 1) = '1'        THEN 'Young Adults'
            WHEN RIGHT(segment, 1) = '2'        THEN 'Middle Aged'
            WHEN RIGHT(segment, 1) IN ('3','4') THEN 'Retirees'
            ELSE 'unknown' END         AS age_band,
       CASE WHEN LEFT(segment, 1) = 'C' THEN 'Couples'
            WHEN LEFT(segment, 1) = 'F' THEN 'Families'
            ELSE 'unknown' END         AS demographic,
       customer_type, transactions, sales,
       ROUND(sales / transactions, 2)  AS avg_transaction
FROM (SELECT STR_TO_DATE(week_date, '%d/%m/%y') AS week_date,
             region, platform, segment, customer_type, transactions, sales
      FROM weekly_sales) AS raw_rows;
```

---

## 2️⃣ Data exploration
| # | Question | Answer |
|---|---|---|
| 1 | Day of week used for `week_date` | **Monday** (all 17,117 rows) |
| 2 | Missing week numbers | Weeks **1–11** and **37–53** (28 weeks). The data only covers mid-March to early September each year |
| 3 | Transactions per year | 2018 **346.4M** · 2019 **365.6M** · 2020 **375.8M** |
| 4 | Sales per region per month | 140 rows. **Oceania** is the largest region every month; Europe the smallest |
| 5 | Transactions per platform | Retail **1,081.9M** · Shopify **5.9M** |
| 6 | Retail vs Shopify % of sales by month | Retail falls from **97.9%** (Mar 2018) to **96.5%** (Aug 2020); Shopify grows from 2.1% to 3.5% |
| 7 | % of sales by demographic per year | Couples 26.4 → 28.7% · Families 32.0 → 32.7% · unknown 41.6 → 38.6% |
| 8 | Biggest Retail contributors | **unknown (40.5%)**, then **Retiree Families (16.7%)** and **Retiree Couples (16.1%)** |
| 9 | Can `avg_transaction` give the yearly average? | **No.** See below |

**Q9, the trap:** averaging `avg_transaction` gives a row with 20 transactions the same weight as one with 1.6 million. The right figure is `SUM(sales) / SUM(transactions)`:

| Year | Platform | AVG of row averages ❌ | Total sales ÷ total transactions ✅ |
|---|---|---|---|
| 2018 | Retail | 42.91 | **36.56** |
| 2018 | Shopify | 188.28 | **192.48** |
| 2019 | Retail | 41.97 | **36.83** |
| 2019 | Shopify | 177.56 | **183.36** |
| 2020 | Retail | 40.64 | **36.56** |
| 2020 | Shopify | 174.87 | **179.03** |

---

## 3️⃣ Before & after analysis (baseline week 2020-06-15)
| Window | Before | After | Change | % |
|---|---|---|---|---|
| 4 weeks | $2,345,878,357 | $2,318,994,169 | **−$26,884,188** | **−1.15%** |
| 12 weeks | $7,126,273,147 | $6,973,947,753 | **−$152,325,394** | **−2.14%** |

**Compared with the same weeks in earlier years** (2020-06-15 is week 24, so I split each year at week 24):

| Year | 4 weeks % | 12 weeks % |
|---|---|---|
| 2018 | −0.19% | +10.54%* |
| 2019 | +0.10% | −0.30% |
| 2020 | **−1.15%** | **−2.14%** |

\* The data starts in week 13 of 2018, so the 2018 "12 weeks before" window has only 11 weeks. Use the 4-week figure for 2018.

In 2018 and 2019 sales were flat across week 24. **2020 is the only year with a clear drop**, which points to the packaging change rather than normal seasonality.

```sql
-- 12 weeks before vs after, in one pass with conditional aggregation
SELECT SUM(CASE WHEN week_date >= DATE_SUB('2020-06-15', INTERVAL 12 WEEK)
                 AND week_date <  '2020-06-15' THEN sales END) AS sales_before,
       SUM(CASE WHEN week_date >= '2020-06-15'
                 AND week_date <  DATE_ADD('2020-06-15', INTERVAL 12 WEEK) THEN sales END) AS sales_after
FROM clean_weekly_sales;
```

---

## 🎯 Which areas were hit hardest? (12 weeks before vs after)
| Dimension | Hit hardest | Held up or grew |
|---|---|---|
| Region | **Asia −3.26%**, Oceania −3.03% | **Europe +4.73%**, Africa −0.54% |
| Platform | **Retail −2.43%** | **Shopify +7.18%** |
| Age band | **unknown −3.34%**, Middle Aged −1.97% | Young Adults −0.92% |
| Demographic | **unknown −3.34%**, Families −1.82% | Couples −0.87% |
| Customer type | **Guest −3.00%**, Existing −2.27% | **New +1.01%** |

## 💡 Recommendations
1. **Pilot first.** Roll out future changes in one smaller region (Europe responded well) before the big Retail markets of Asia and Oceania.
2. **Tell Retail and guest shoppers early.** In-store and guest customers were least prepared for the change. Explain it at the shelf and the checkout, before it happens.
3. **Collect segment data.** The "unknown" segment is about 40% of sales and fell the most. Encouraging sign-ups would show who is really affected next time.
4. **Lean on Shopify.** Online sales grew through the change, so promotions there can soften a Retail dip.

## 🛠️ Skills used
`STR_TO_DATE`, `DAYOFYEAR`, `CASE WHEN` mapping, `CREATE TABLE … AS SELECT`, conditional aggregation, window functions (`SUM() OVER ()`, `ROW_NUMBER()`), **recursive CTE + gaps and islands** (missing weeks), `DATE_ADD` / `DATE_SUB` windows, `UNION ALL` to compare dimensions side by side.

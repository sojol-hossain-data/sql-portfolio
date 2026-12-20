# 👕 Case Study #7 — Balanced Tree Clothing Co.

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-7/).

🧠 [`solutions.sql`](solutions.sql): every query for High Level Sales, Transaction and Product Analysis, the bonus hierarchy question and a one-query monthly report. The data (4 tables, 15,095 sales rows) is on the [case study page](https://8weeksqlchallenge.com/case-study-7/).

## 🧾 The business problem
Balanced Tree is a clothing brand. The CEO wants the merchandising team to understand **sales performance by product, segment and category**, and to produce a **financial report the team can run every month**.

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `sales` | 15,095 | One row per product per transaction: quantity, price, % discount, member flag, Jan–Mar 2021 |
| `product_details` | 12 | Product, price, category (Mens / Womens), segment and style |
| `product_hierarchy` | 18 | Category → Segment → Style tree (bonus question only) |
| `product_prices` | 12 | Price per style (bonus question only) |

**Details that matter:**
- `discount` is a **percentage** (17 = 17% off), so discount amount = `qty * price * discount / 100`.
- Each transaction has one discount and one member value, and no product appears twice in a transaction.
- The setup script declares `member BOOLEAN` but inserts `'t'` / `'f'`. MySQL 8's strict mode rejects that (error 1366), so I loaded it with `member VARCHAR(1)`. The queries use `CAST(member AS CHAR) IN ('t', '1')`, so they work with either column type.

---

## 1️⃣ High level sales analysis
| # | Question | Answer |
|---|---|---|
| 1 | Total quantity sold | **45,216** |
| 2 | Revenue before discount | **$1,289,453** |
| 3 | Total discount | **$156,229.14** (12.1% of revenue) |

## 2️⃣ Transaction analysis
| # | Question | Answer |
|---|---|---|
| 1 | Unique transactions | **2,500** |
| 2 | Unique products per transaction | **6.04** on average |
| 3 | Revenue per transaction: 25th / 50th / 75th percentile | **$375.75 / $509.50 / $647.00** before discount ($326.41 / $441.23 / $572.76 after) |
| 4 | Average discount per transaction | **$62.49** |
| 5 | Members vs non-members | **60.2%** / 39.8% of transactions |
| 6 | Average revenue per transaction | Members **$516.27** · Non-members **$515.04** |

MySQL has no `PERCENTILE_CONT`, so I ranked the transactions with `ROW_NUMBER()` and interpolated between the two nearest values, which gives the same result.

## 3️⃣ Product analysis
| # | Question | Answer |
|---|---|---|
| 1 | Top 3 products by revenue | **Blue Polo Shirt** $217,683 · **Grey Fashion Jacket** $209,304 · **White Tee Shirt** $152,000 |
| 2 | Revenue by segment | Shirt $406,143 · Jacket $366,983 · Socks $307,977 · Jeans $208,350 |
| 3 | Top seller (quantity) per segment | Jacket: Grey Fashion (3,876) · Jeans: Navy Oversized (3,856) · Shirt: Blue Polo (3,819) · Socks: Navy Solid (3,792) |
| 4 | Revenue by category | Mens **$714,120** · Womens **$575,333** |
| 5 | Top seller per category | Womens: Grey Fashion Jacket · Mens: Blue Polo Shirt |
| 6 | Product share of its segment | Grey Fashion is **57.0%** of Jacket revenue; Black Straight is 58.2% of Jeans; Teal Button Up is only 9.0% of Shirts |
| 7 | Segment share of its category | Mens: Shirt 56.9% / Socks 43.1% · Womens: Jacket 63.8% / Jeans 36.2% |
| 8 | Share of total revenue | Mens **55.4%** · Womens **44.6%** |
| 9 | Transaction penetration | Every product is in **49.7%–51.2%** of transactions (Navy Solid Socks highest) |
| 10 | Most common 3-product combination | **White Tee Shirt + Grey Fashion Jacket + Teal Button Up Shirt** (352 transactions) |

```sql
-- C10: every set of 3 products bought together, counted once
SELECT s1.prod_id, s2.prod_id, s3.prod_id, COUNT(*) AS times_bought_together
FROM sales s1
JOIN sales s2 ON s1.txn_id = s2.txn_id AND s1.prod_id < s2.prod_id
JOIN sales s3 ON s1.txn_id = s3.txn_id AND s2.prod_id < s3.prod_id
GROUP BY s1.prod_id, s2.prod_id, s3.prod_id
ORDER BY times_bought_together DESC;
```

## ⭐ Bonus: rebuild `product_details` in one query
The hierarchy table is a tree (Category → Segment → Style). Joining it to itself three times rebuilds all 12 product rows, and a check query confirms **12 of 12 rows match** `product_details` exactly.

```sql
SELECT pp.product_id, pp.price,
       CONCAT(style.level_text, ' ', segment.level_text, ' - ', category.level_text) AS product_name,
       category.id, segment.id, style.id,
       category.level_text, segment.level_text, style.level_text
FROM product_prices pp
JOIN product_hierarchy style    ON pp.id = style.id
JOIN product_hierarchy segment  ON style.parent_id = segment.id
JOIN product_hierarchy category ON segment.parent_id = category.id;
```

## 📅 Extra: the monthly report in one query
| Month | Transactions | Revenue before discount | Revenue after discount |
|---|---|---|---|
| Jan 2021 | 828 | $420,672 | $369,082.90 |
| Feb 2021 | 812 | $421,554 | $369,892.63 |
| Mar 2021 | 860 | $447,227 | $394,248.33 |

## 💡 Insights
1. **Two products carry the business.** Blue Polo Shirt and Grey Fashion Jacket alone make up **33%** of revenue.
2. **Quantity is flat, price drives revenue.** All 4 segments sell about 11,200–11,400 units, but Shirts earn nearly **2×** what Jeans earn.
3. **Membership doesn't change basket size.** Members spend $516 per transaction and non-members $515, so the loyalty programme isn't raising spend yet.
4. **Discounts cost 12% of revenue** ($156K in one quarter), with an average discount of about 12% on every transaction.
5. **Teal Button Up Shirt is the weak spot:** 9% of Shirt revenue, yet it is in the most popular 3-product bundle, so it may work better as a bundle add-on than as a hero product.

## 🛠️ Skills used
Window functions (`RANK`, `ROW_NUMBER`, `SUM() OVER (PARTITION BY …)`), percentile interpolation, 3-way self-joins, self-joining a hierarchy table, CTEs, conditional aggregation, `DATE_FORMAT` monthly reporting.

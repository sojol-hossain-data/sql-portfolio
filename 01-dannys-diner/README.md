# 🍜 Case Study #1 — Danny's Diner

**Solved by Md Sojol Hossain · MySQL 8.0 · [See the LinkedIn posts](https://www.linkedin.com/in/sojol-hossain-data/recent-activity/all/)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-1/).

## 🧾 The business problem
Danny runs a small Japanese restaurant that sells sushi, curry and ramen. He wants to use his sales data to understand his customers (how often they visit, how much they spend, what they like) and decide whether to **expand his loyalty programme**.

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `sales` | 15 | `customer_id`, `order_date`, `product_id` |
| `menu` | 3 | `product_id`, `product_name`, `price` |
| `members` | 2 | `customer_id`, `join_date` |

```
members ──< sales >── menu
(customer_id)    (product_id)
```
Customer C appears in `sales` but not in `members`, so the bonus tables use a `LEFT JOIN` to keep C.

📄 [`schema.sql`](schema.sql) · 🧠 [`solutions.sql`](solutions.sql)

---

## ✅ Questions and answers

### Q1. How much did each customer spend?
```sql
SELECT s.customer_id, SUM(m.price) AS total_spent
FROM sales s
JOIN menu m ON s.product_id = m.product_id
GROUP BY s.customer_id;
```
**A $76 · B $74 · C $36.** A and B spend about the same; C spends about half as much.

### Q2. How many days did each customer visit?
```sql
SELECT customer_id, COUNT(DISTINCT order_date) AS visit_days
FROM sales
GROUP BY customer_id;
```
**A 4 · B 6 · C 2.** `DISTINCT` matters: two orders on the same day are one visit.

### Q3. What was each customer's first item?
```sql
WITH ranked AS (
  SELECT s.customer_id, m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id ORDER BY s.order_date) AS rnk
  FROM sales s JOIN menu m ON s.product_id = m.product_id
)
SELECT customer_id, GROUP_CONCAT(DISTINCT product_name) AS first_items
FROM ranked WHERE rnk = 1
GROUP BY customer_id;
```
**A curry + sushi · B curry · C ramen.** The data has dates but no times, so same-day items tie. `DENSE_RANK` keeps the tie, while `ROW_NUMBER` would quietly pick one.

### Q4. What is the most purchased item, and how many times was it bought?
```sql
SELECT m.product_name, COUNT(*) AS times_purchased
FROM sales s JOIN menu m ON s.product_id = m.product_id
GROUP BY m.product_name
ORDER BY times_purchased DESC
LIMIT 1;
```
**Ramen, 8 of 15 orders.** More than half of all orders are ramen.

### Q5. Which item was most popular for each customer?
```sql
WITH item_counts AS (
  SELECT s.customer_id, m.product_name, COUNT(*) AS order_count,
         DENSE_RANK() OVER (PARTITION BY s.customer_id ORDER BY COUNT(*) DESC) AS rnk
  FROM sales s JOIN menu m ON s.product_id = m.product_id
  GROUP BY s.customer_id, m.product_name
)
SELECT customer_id, product_name, order_count
FROM item_counts WHERE rnk = 1;
```
**A ramen (3) · B curry, ramen and sushi (2 each) · C ramen (3).** B likes the whole menu equally, so all three rows are returned.

### Q6. What did each member buy first after joining?
```sql
WITH after_join AS (
  SELECT s.customer_id, s.order_date, m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id ORDER BY s.order_date) AS rnk
  FROM sales s
  JOIN members mb ON s.customer_id = mb.customer_id
  JOIN menu m     ON s.product_id  = m.product_id
  WHERE s.order_date >= mb.join_date
)
SELECT customer_id, order_date, product_name
FROM after_join WHERE rnk = 1;
```
**A curry (Jan 7) · B sushi (Jan 11).** Assumption: an order on the join date counts as a member order.

### Q7. What did each member buy just before joining?
```sql
WITH before_join AS (
  SELECT s.customer_id, s.order_date, m.product_name,
         DENSE_RANK() OVER (PARTITION BY s.customer_id ORDER BY s.order_date DESC) AS rnk
  FROM sales s
  JOIN members mb ON s.customer_id = mb.customer_id
  JOIN menu m     ON s.product_id  = m.product_id
  WHERE s.order_date < mb.join_date
)
SELECT customer_id, GROUP_CONCAT(product_name) AS items
FROM before_join WHERE rnk = 1
GROUP BY customer_id;
```
**A curry + sushi (Jan 1) · B sushi (Jan 4).** Ordering by date `DESC` makes the latest visit before joining rank 1.

### Q8. How many items and how much did each member spend before joining?
```sql
SELECT s.customer_id, COUNT(*) AS total_items, SUM(m.price) AS amount_spent
FROM sales s
JOIN members mb ON s.customer_id = mb.customer_id
JOIN menu m     ON s.product_id  = m.product_id
WHERE s.order_date < mb.join_date
GROUP BY s.customer_id;
```
**A 2 items, $25 · B 3 items, $40.**

### Q9. $1 = 10 points and sushi earns 2x. How many points does each customer have?
```sql
SELECT s.customer_id,
       SUM(CASE WHEN m.product_name = 'sushi' THEN m.price * 20
                ELSE m.price * 10 END) AS points
FROM sales s JOIN menu m ON s.product_id = m.product_id
GROUP BY s.customer_id;
```
**A 860 · B 940 · C 360.**

### Q10. Members earn 2x on everything in their first week (join date included). Points for A and B at the end of January?
```sql
SELECT s.customer_id,
       SUM(CASE
             WHEN s.order_date BETWEEN mb.join_date
                              AND DATE_ADD(mb.join_date, INTERVAL 6 DAY) THEN m.price * 20
             WHEN m.product_name = 'sushi' THEN m.price * 20
             ELSE m.price * 10
           END) AS january_points
FROM sales s
JOIN members mb ON s.customer_id = mb.customer_id
JOIN menu m     ON s.product_id  = m.product_id
WHERE s.order_date <= '2021-01-31'
GROUP BY s.customer_id;
```
**A 1,370 · B 820.** "First week including the join date" means join date **+ 6** days. With + 7, B's total wrongly jumps to 940.

---

## 🎁 Bonus: tables for the team
Danny's team wants ready-made tables they can read without writing SQL. Full queries are in [`solutions.sql`](solutions.sql).

**Join All The Things:** one table of every order with a `member` flag (Y/N). C is always N, and A and B switch to Y on their join date.

**Rank All The Things:** ranks member purchases only, with `NULL` for non-member rows. Partitioning by `customer_id, member` restarts the count at the join date.

| customer_id | order_date | product_name | price | member | ranking |
|---|---|---|---|---|---|
| A | 2021-01-01 | curry | 15 | N | NULL |
| A | 2021-01-01 | sushi | 10 | N | NULL |
| A | 2021-01-07 | curry | 15 | Y | 1 |
| A | 2021-01-10 | ramen | 12 | Y | 2 |
| A | 2021-01-11 | ramen | 12 | Y | 3 |
| A | 2021-01-11 | ramen | 12 | Y | 3 |
| B | 2021-01-01 | curry | 15 | N | NULL |
| B | 2021-01-02 | curry | 15 | N | NULL |
| B | 2021-01-04 | sushi | 10 | N | NULL |
| B | 2021-01-11 | sushi | 10 | Y | 1 |
| B | 2021-01-16 | ramen | 12 | Y | 2 |
| B | 2021-02-01 | ramen | 12 | Y | 3 |
| C | 2021-01-01 | ramen | 12 | N | NULL |
| C | 2021-01-01 | ramen | 12 | N | NULL |
| C | 2021-01-07 | ramen | 12 | N | NULL |

---

## 💡 What the data tells Danny
- **Ramen drives the business:** 8 of 15 orders, and customer C has ordered nothing else.
- **Members spend more after joining:** A spent $25 before joining and $51 in the 2x-points week right after.
- **B is the most loyal visitor:** 6 visit days, spread across the whole menu.
- **C is the next member to win:** a regular ramen buyer who hasn't joined yet.

**Recommendation:** keep the loyalty programme and invite customer C with a ramen offer. With only 3 customers, this is a hypothesis to test, not proof.

## 🧠 SQL techniques used
`JOIN` and `LEFT JOIN` · CTEs (`WITH`) · `DENSE_RANK() OVER (PARTITION BY … ORDER BY …)` · `CASE WHEN` · `DATE_ADD` · `COUNT(DISTINCT …)` · `GROUP_CONCAT`

## ▶️ Run it
```sql
SOURCE schema.sql;
SOURCE solutions.sql;
```
Requires **MySQL 8.0+** (for window functions and CTEs).

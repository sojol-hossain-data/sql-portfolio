# 🍕 Case Study #2 — Pizza Runner

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-2/).

📄 [`schema.sql`](schema.sql) (raw data) · 🧠 [`solutions.sql`](solutions.sql) (cleaning + all 28 answers)

## 🧾 The business problem
Danny runs a pizza delivery business with freelance "runners". He has order, delivery and recipe data, but it is messy. He needs it cleaned and analysed so he can plan staffing, improve delivery and understand what customers order.

## 🗂️ Data
`runners` · `customer_orders` · `runner_orders` · `pizza_names` · `pizza_recipes` · `pizza_toppings`

---

## 🧹 Step 0: Data cleaning
The raw tables can't be analysed as they are:

| Problem in the raw data | What I did |
|---|---|
| "No change" stored 4 ways: `''`, `'null'` text, `NULL`, `'NaN'` | Converted all of them to real `NULL` |
| Distances like `'20km'`, `'23.4 km'`, `'10'` | Removed the `km` text and cast to `DECIMAL(5,1)`, keeping decimals |
| Durations like `'32 minutes'`, `'20 mins'`, `'25mins'` | Removed the text and cast to whole minutes |
| `pickup_time` stored as text, with `'null'` | Cast to `DATETIME` |
| Topping lists stored as `'1, 2, 3'` in one cell | Split into rows with `JSON_TABLE` |
| Order 4 has two identical pizza rows | Gave every pizza its own `pizza_row_id` |

```sql
CASE WHEN r.distance IS NULL OR r.distance IN ('', 'null') THEN NULL
     ELSE CAST(TRIM(REPLACE(REPLACE(LOWER(r.distance), 'km', ''), ' ', ''))
               AS DECIMAL(5,1))
END AS distance_km
```
> **Lesson learned:** my first version used `REGEXP_REPLACE` and my MySQL run turned 13.4 and 23.4 km into whole numbers. That changed the final profit by $0.36. Checking the cleaned table before analysing it caught the problem.

---

## 🅰️ A. Pizza metrics
| # | Question | Answer |
|---|---|---|
| A1 | Pizzas ordered | **14** |
| A2 | Unique customer orders | **10** |
| A3 | Successful orders per runner | Runner 1: **4** · Runner 2: **3** · Runner 3: **1** |
| A4 | Delivered pizzas by type | Meatlovers **9** · Vegetarian **3** |
| A5 | Ordered by customer (Meat / Veg) | 101: 2/1 · 102: 2/1 · 103: 3/1 · 104: 3/0 · 105: 0/1 |
| A6 | Most pizzas delivered in one order | **3** (order 4) |
| A7 | Delivered pizzas with ≥1 change / no change | 101: 0/2 · 102: 0/3 · 103: 3/0 · 104: 2/1 · 105: 1/0 |
| A8 | Delivered pizzas with both exclusions and extras | **1** |
| A9 | Pizzas ordered by hour | 11:00 → 1 · 13:00 → 3 · 18:00 → 3 · 19:00 → 1 · 21:00 → 3 · 23:00 → 3 |
| A10 | Orders by day of week | Wednesday **5** · Thursday 2 · Saturday 2 · Friday 1 |

```sql
-- A7: count changed vs unchanged pizzas, delivered orders only
SELECT c.customer_id,
       SUM(CASE WHEN c.exclusions IS NOT NULL OR c.extras IS NOT NULL THEN 1 ELSE 0 END) AS at_least_1_change,
       SUM(CASE WHEN c.exclusions IS NULL AND c.extras IS NULL THEN 1 ELSE 0 END)     AS no_changes
FROM customer_orders_clean c
JOIN runner_orders_clean r ON c.order_id = r.order_id
WHERE r.cancellation IS NULL
GROUP BY c.customer_id;
```

## 🅱️ B. Runner and customer experience
| # | Question | Answer |
|---|---|---|
| B1 | Runner sign-ups per week (from 1 Jan 2021) | Week 1: **2** · Week 2: **1** · Week 3: **1** |
| B2 | Avg minutes to pick up an order | Runner 1: **14.3** · Runner 2: **20.0** · Runner 3: **10.5** |
| B3 | Do more pizzas take longer to prepare? | **Yes.** 1 pizza: 12.4 min · 2 pizzas: 18.4 min · 3 pizzas: 29.3 min (about 10 min per pizza) |
| B4 | Avg distance per customer | 101: 20.0 km · 102: 18.4 · 103: 23.4 · 104: 10.0 · 105: 25.0 |
| B5 | Longest minus shortest delivery | 40 − 10 = **30 minutes** |
| B6 | Average speed per delivery | 35.1 to 93.6 km/h (see below) |
| B7 | Successful delivery % | Runner 1: **100%** · Runner 2: **75%** · Runner 3: **50%** |

**B6 trend:** runner 1 got faster over time (37.5 → 60 km/h). Runner 2 ranges from 35.1 to **93.6 km/h**. 93.6 km/h isn't realistic for a city delivery, so that record (order 8) should be checked with the runner.

```sql
-- B2: one row per order first, so a 3-pizza order isn't counted 3 times
WITH orders AS (
  SELECT order_id, MIN(order_time) AS order_time
  FROM customer_orders_clean GROUP BY order_id
)
SELECT r.runner_id,
       ROUND(AVG(TIMESTAMPDIFF(SECOND, o.order_time, r.pickup_time)) / 60, 1) AS avg_minutes_to_pickup
FROM runner_orders_clean r
JOIN orders o ON r.order_id = o.order_id
WHERE r.cancellation IS NULL
GROUP BY r.runner_id;
```

## 🅲 C. Ingredient optimisation
| # | Question | Answer |
|---|---|---|
| C1 | Standard ingredients | **Meatlovers:** Bacon, BBQ Sauce, Beef, Cheese, Chicken, Mushrooms, Pepperoni, Salami · **Vegetarian:** Cheese, Mushrooms, Onions, Peppers, Tomato Sauce, Tomatoes |
| C2 | Most common extra | **Bacon** (added 4 times) |
| C3 | Most common exclusion | **Cheese** (removed 4 times) |
| C4 | Order item text, e.g. | `Meatlovers - Exclude BBQ Sauce, Mushrooms - Extra Bacon, Cheese` |
| C5 | Ingredient list with 2x, e.g. | `Meatlovers: 2xBacon, Beef, 2xCheese, Chicken, Pepperoni, Salami` |
| C6 | Ingredients used in delivered pizzas | Bacon **12** · Mushrooms **11** · Cheese **10** · Beef, Chicken, Pepperoni, Salami **9** · BBQ Sauce **8** · Onions, Peppers, Tomato Sauce, Tomatoes **3** |

```sql
-- C5 idea: recipe toppings, minus exclusions, plus extras.
-- A topping in the recipe that is also added as an extra appears twice -> "2x".
SELECT c.pizza_row_id, rt.topping_id
FROM customer_orders_clean c
JOIN recipe_toppings rt ON c.pizza_id = rt.pizza_id
WHERE c.exclusions IS NULL OR NOT FIND_IN_SET(rt.topping_id, c.exclusions)
UNION ALL
SELECT c.pizza_row_id, jt.topping_id
FROM customer_orders_clean c
JOIN JSON_TABLE(CONCAT('[', c.extras, ']'), '$[*]' COLUMNS (topping_id INT PATH '$')) jt
WHERE c.extras IS NOT NULL;
```

## 🅳 D. Pricing and ratings
| # | Question | Answer |
|---|---|---|
| D1 | Revenue (Meatlovers $12, Vegetarian $10) | **$138** |
| D2 | Revenue with $1 per extra | **$142** |
| D3 | Ratings table design | `runner_ratings`: one rating per order, `rating` limited to 1–5 with a `CHECK`, optional comment, timestamp. Sample ratings added for the 8 delivered orders |
| D4 | Combined delivery table | One row per delivered order: customer, runner, rating, order and pickup times, wait time, duration, speed and pizza count |
| D5 | Left over after paying runners $0.30/km | $138 − $43.56 = **$94.44** |

```sql
-- D3: the ratings table
CREATE TABLE runner_ratings (
  order_id INT      NOT NULL PRIMARY KEY,
  rating   TINYINT  NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment  VARCHAR(255) NULL,
  rated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);
```

---

## 💡 What the data tells Danny
- **2 of 10 orders were cancelled** (one by the restaurant, one by the customer). Runner 3 completed only 1 of 2 orders.
- **Meatlovers is the main product:** 9 of 12 delivered pizzas.
- **Kitchen time grows with order size,** at about 10 minutes per pizza. Larger orders need an earlier pickup estimate.
- **Demand clusters at lunch and in the evening** (13:00, 18:00, 21:00, 23:00), and **Wednesday** is the busiest day.
- **Bacon is the most popular extra and cheese the most removed,** which is useful for stock planning.
- **Runner pay takes about 32% of pizza revenue** ($43.56 of $138).
- **Data quality:** one delivery implies 93.6 km/h, so the app's distance or time capture should be checked.

**Recommendation:** keep the most stock of bacon, mushrooms and cheese, and staff the kitchen for the evening peaks. Also follow up on cancellations and implausible delivery records. With only 10 orders these are early signals, not firm conclusions.

## 🧠 SQL techniques used
Data cleaning (`CASE`, `TRIM`, `REPLACE`, `CAST`) · CTEs · `ROW_NUMBER()` · `JSON_TABLE` to split lists · `FIND_IN_SET` · `GROUP_CONCAT` · `TIMESTAMPDIFF` · `CHECK` constraints

## ▶️ Run it
```sql
SOURCE schema.sql;     -- creates pizza_runner with the raw data
SOURCE solutions.sql;  -- cleans the data and answers all 28 questions
```
Requires **MySQL 8.0.16+** (window functions, `JSON_TABLE`, enforced `CHECK`).

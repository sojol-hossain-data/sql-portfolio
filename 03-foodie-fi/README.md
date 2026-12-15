# 🎬 Case Study #3 — Foodie-Fi

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-3/).

🧠 [`solutions.sql`](solutions.sql): every query for sections A–D. The `plans` and `subscriptions` data is on the [case study page](https://8weeksqlchallenge.com/case-study-3/).

## 🧾 The business problem
Foodie-Fi is a food-video streaming subscription. Every customer starts on a 7-day free trial, then moves to basic monthly ($9.90), pro monthly ($19.90) or pro annual ($199), or churns. Danny wants to understand the customer journey, churn and revenue so he can make data-driven decisions about new features and investment.

## 🗂️ Data
| Table | What it holds |
|---|---|
| `plans` | 5 plans: trial, basic monthly, pro monthly, pro annual, churn |
| `subscriptions` | 2,650 plan changes for 1,000 customers (`customer_id`, `plan_id`, `start_date`) |

---

## 🅰️ A. Customer journey (8 sample customers)
```sql
SELECT s.customer_id, p.plan_name, p.price, s.start_date,
       DATEDIFF(s.start_date, MIN(s.start_date) OVER (PARTITION BY s.customer_id)) AS days_since_joining
FROM subscriptions s
JOIN plans p ON s.plan_id = p.plan_id
WHERE s.customer_id IN (1, 2, 11, 13, 15, 16, 18, 19)
ORDER BY s.customer_id, s.start_date;
```
| Customer | Journey |
|---|---|
| 1 | Trial (1 Aug 2020) → **basic monthly** after 7 days, and stayed |
| 2 | Trial (20 Sep) → straight to **pro annual**, the highest-value path |
| 11 | Trial (19 Nov) → **churned** as soon as the trial ended |
| 13 | Trial (15 Dec) → basic monthly → upgraded to **pro monthly** about 3 months later (Mar 2021) |
| 15 | Trial (17 Mar) → pro monthly → **churned** after about 5 weeks (29 Apr) |
| 16 | Trial (31 May) → basic monthly → upgraded to **pro annual** after about 4½ months |
| 18 | Trial (6 Jul) → **pro monthly**, and stayed |
| 19 | Trial (22 Jun) → pro monthly → upgraded to **pro annual** 2 months later |

Every customer makes their first decision exactly 7 days after joining. The risky moments are the end of the trial (customer 11) and the first month on a paid plan (customer 15).

---

## 🅱️ B. Data analysis questions
| # | Question | Answer |
|---|---|---|
| B1 | Customers Foodie-Fi has ever had | **1,000** |
| B2 | Trial starts per month (2020) | Between **68** (Feb) and **94** (Mar), about 83 a month |
| B3 | Plan events after 2020 | basic monthly **8** · pro monthly **60** · pro annual **63** · churn **71** · trial 0 |
| B4 | Customers who churned | **307 (30.7%)** |
| B5 | Churned straight after the free trial | **92 (9%)** |
| B6 | First plan after the trial | basic monthly **546 (54.6%)** · pro monthly **325 (32.5%)** · churn **92 (9.2%)** · pro annual **37 (3.7%)** |
| B7 | Plan mix at 31 Dec 2020 | pro monthly **326 (32.6%)** · churn **236 (23.6%)** · basic monthly **224 (22.4%)** · pro annual **195 (19.5%)** · trial **19 (1.9%)** |
| B8 | Upgrades to annual in 2020 | **195** |
| B9 | Average days from joining to annual | **105 days** (258 annual customers) |
| B10 | Days to annual, in 30-day periods | 0–30: **49** · 31–60: 24 · 61–90: 34 · 91–120: 35 · 121–150: **42** · 151–180: 36 · 181–210: 26 · 211+: 12 |
| B11 | Pro monthly → basic monthly downgrades in 2020 | **0** |

```sql
-- B7: each customer's latest plan that had started by 31 Dec 2020
WITH plan_at_year_end AS (
  SELECT customer_id, plan_id,
         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY start_date DESC) AS rn
  FROM subscriptions
  WHERE start_date <= '2020-12-31'
)
SELECT p.plan_name,
       COUNT(y.customer_id) AS customers,
       ROUND(100 * COUNT(y.customer_id) / (SELECT COUNT(*) FROM plan_at_year_end WHERE rn = 1), 1) AS pct
FROM plans p
LEFT JOIN plan_at_year_end y ON p.plan_id = y.plan_id AND y.rn = 1
GROUP BY p.plan_id, p.plan_name;
```

```sql
-- B11: LEAD() looks at each customer's next plan
WITH next_plan AS (
  SELECT customer_id, plan_id,
         LEAD(plan_id)    OVER (PARTITION BY customer_id ORDER BY start_date) AS plan_after,
         LEAD(start_date) OVER (PARTITION BY customer_id ORDER BY start_date) AS date_after
  FROM subscriptions
)
SELECT COUNT(*) AS pro_to_basic_downgrades_2020
FROM next_plan
WHERE plan_id = 2 AND plan_after = 1
  AND date_after BETWEEN '2020-01-01' AND '2020-12-31';
```

---

## 🅲 C. Challenge: a 2020 payments table
The task was to build `payments_2020` from the subscription history, following the billing rules:
- Monthly plans are billed on the same day each month as their start date.
- Basic → pro upgrades start immediately, and the first pro payment is reduced by the basic amount already paid.
- Pro monthly → pro annual upgrades are paid at the end of the current billing month.
- No payments after churn.

I used a **recursive CTE** to generate one row per monthly payment until the plan changed, the customer churned or 2020 ended. Window functions (`LAG`, `LEAD`, `ROW_NUMBER`) handled the upgrade rules and the payment order.

```sql
WITH RECURSIVE monthly_payments AS (
  SELECT customer_id, plan_id, price, start_date, next_start,
         0 AS n, start_date AS payment_date
  FROM plan_periods
  WHERE plan_id IN (1, 2) AND start_date <= '2020-12-31'
  UNION ALL
  SELECT customer_id, plan_id, price, start_date, next_start,
         n + 1, DATE_ADD(start_date, INTERVAL n + 1 MONTH)
  FROM monthly_payments
  WHERE DATE_ADD(start_date, INTERVAL n + 1 MONTH) <= '2020-12-31'
    AND (next_start IS NULL OR DATE_ADD(start_date, INTERVAL n + 1 MONTH) < next_start)
)
...
```

**Result:** 4,446 payments from 891 paying customers, **$100,555** in 2020.

| Plan | Payments | 2020 revenue |
|---|---|---|
| basic monthly | 2,036 | $20,156.40 |
| pro monthly | 2,215 | **$42,464.80** |
| pro annual | 195 | $37,933.80 |

The output matches the example in the brief. For example, customer 16 pays basic monthly from June to October, then **$189.10** for pro annual ($199 less the $9.90 basic payment), and customer 19 moves from pro monthly to pro annual at the end of their billing month.

---

## 🅳 D. Outside-the-box questions

**D1. How would you calculate Foodie-Fi's rate of growth?**
Use month-over-month growth: (this month − last month) ÷ last month × 100, applied to revenue and to paying customers.

| Month | Revenue | Growth |
|---|---|---|
| Jan 2020 | $1,272.10 | – |
| Apr | $5,675.30 | +38.3% |
| Jul | $9,583.10 | +17.4% |
| Oct | $14,050.10 | +15.1% |
| **Nov** | $12,029.30 | **−14.4%** |
| Dec | $12,625.90 | +5.0% |

The November dip isn't lost customers. Monthly payers kept rising (516 → 535), but fewer annual plans were bought (32 → 20). Annual payments arrive in lumps, so a fairer growth measure is **monthly recurring revenue (MRR)**, with each annual plan counted as $199 ÷ 12 a month.

**D2. Which key metrics should management track?**
MRR and its growth · active paying customers by plan · trial-to-paid conversion (currently 91%) · churn rate per month and churn straight after the trial (9%) · upgrade rate and days to upgrade (105 days to annual on average) · average revenue per user · customer lifetime value.

**D3. Which customer journeys would you analyse to improve retention?**
- **End of the trial:** 92 customers churned right away. What did they watch, and how much, during the trial?
- **The first paid months:** customers like #15 paid and then left within weeks.
- **Upgrade paths:** basic → pro → annual. What makes customers like #16 and #19 commit to annual?
- **Customers who stay on basic for months:** what would move them to pro?

**D4. What would you ask in an exit survey?**
1. What is the main reason you're cancelling? (price, not enough content, not using it enough, technical problems, switching to another service, other)
2. How often did you use Foodie-Fi in the last month?
3. Which feature or content did you value most?
4. What would have made you stay? (lower price, a pause option, more content…)
5. How likely are you to come back or recommend us? (0–10)

**D5. Which levers could reduce churn, and how would you test them?**
- **Better onboarding during the trial:** personalised recommendations and reminders before the trial ends.
- **A cheaper option or a pause plan** for customers who mention price, instead of cancelling.
- **An annual-plan discount** for loyal monthly customers. Annual customers can't churn mid-year.
- **Win-back offers** for recently churned customers.

**How to test them:** run each idea as an **A/B test**, with a test group and a control group of similar customers. Compare 30, 60 and 90-day churn, trial-to-paid conversion and MRR between the groups, and only roll out changes that make a statistically significant difference.

---

## 💡 What the data tells Foodie-Fi
- **The trial works:** 91% of customers move to a paid plan, mostly basic monthly (55%).
- **Churn is the big problem:** 30.7% of customers churned, and at the end of 2020 nearly 1 in 4 customers (23.6%) was on the churn plan.
- **Pro monthly is the revenue engine,** bringing in 42% of 2020 revenue ($42.5k of $100.6k).
- **Annual upgrades take time:** 105 days on average, with peaks in the first month and at 4–5 months.
- **Nobody downgraded from pro to basic in 2020,** so customers who try pro keep it or leave entirely.

**Recommendation:** focus on the first 30 days after the trial and on moving monthly customers to annual plans. Those two changes protect the most revenue.

## 🧠 SQL techniques used
Window functions (`ROW_NUMBER`, `LAG`, `LEAD`, `MIN() OVER`) · named `WINDOW` · **recursive CTE** · conditional aggregation (`COUNT(DISTINCT CASE …)`) · date functions (`DATEDIFF`, `DATE_ADD`, `TIMESTAMPDIFF`, `DATE_FORMAT`) · `INSERT … SELECT` to build a table

## ▶️ Run it
Load `plans` and `subscriptions` into a `foodie_fi` schema, then:
```sql
SOURCE solutions.sql;
```
Requires **MySQL 8.0+**. The file drops and rebuilds `payments_2020`, so it's safe to run more than once.

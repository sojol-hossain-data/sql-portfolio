# 🦞 Case Study #6 — Clique Bait

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-6/).

🧠 [`solutions.sql`](solutions.sql): every query for Digital Analysis, Product Funnel Analysis and Campaigns Analysis, plus 5 business insights. The data (5 tables, 32,734 events) is on the [case study page](https://8weeksqlchallenge.com/case-study-6/).

## 🧾 The business problem
Clique Bait is an online seafood store. Danny wants to understand how visitors move through the website, **where they drop out of the purchase funnel**, and whether his **3 marketing campaigns and on-site ads** actually drove sales.

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `users` | 1,782 | 500 users and their cookies (one user can have several) |
| `events` | 32,734 | Every page view, cart add, purchase, ad impression and ad click, Jan–May 2020 |
| `event_identifier` | 5 | Event type names |
| `page_hierarchy` | 13 | Pages, with the product and category for the 9 product pages |
| `campaign_identifier` | 3 | Campaign names, products and dates |

**Two details that matter:**
- A purchase is logged on the **Confirmation page**, not on a product page. So a product counts as purchased when it was added to the cart in a visit that ends in a purchase.
- `event_time` is stored in whole seconds, so events inside a visit are ordered by `sequence_number`.

---

## 1️⃣ Digital analysis
| # | Question | Answer |
|---|---|---|
| 1 | Users | **500** |
| 2 | Cookies per user | **3.56** on average |
| 3 | Unique visits per month | Jan **876** · Feb **1,488** · Mar **916** · Apr **248** · May **36** |
| 4 | Events by type | Page View **20,928** · Add to Cart **8,451** · Purchase **1,777** · Ad Impression **876** · Ad Click **702** |
| 5 | Visits with a purchase | **49.86%** |
| 6 | Checkout viewed but no purchase | **15.50%** of checkout visits (9.15% of all visits) |
| 7 | Top 3 pages by views | All Products **3,174** · Checkout **2,103** · Home Page **1,782** |
| 8 | Views / cart adds by category | Shellfish **6,204 / 3,792** · Fish **4,633 / 2,789** · Luxury **3,032 / 1,870** |
| 9 | Top 3 products by purchases | Lobster **754** · Oyster **726** · Crab **719** |

---

## 2️⃣ Product funnel analysis
One query builds `product_summary` (and a second builds `category_summary`):

| Product | Views | Cart adds | Abandoned | Purchases |
|---|---|---|---|---|
| Salmon | 1,559 | 938 | 227 | 711 |
| Kingfish | 1,559 | 920 | 213 | 707 |
| Tuna | 1,515 | 931 | 234 | 697 |
| Russian Caviar | 1,563 | 946 | **249** | 697 |
| Black Truffle | 1,469 | 924 | 217 | 707 |
| Abalone | 1,525 | 932 | 233 | 699 |
| Lobster | 1,547 | **968** | 214 | **754** |
| Crab | 1,564 | 949 | 230 | 719 |
| Oyster | **1,568** | 943 | 217 | 726 |

```sql
-- A cart add is "purchased" if its visit has a purchase event, otherwise "abandoned"
SUM(CASE WHEN event_type = 2 AND pv.visit_id IS NULL     THEN 1 ELSE 0 END) AS abandoned,
SUM(CASE WHEN event_type = 2 AND pv.visit_id IS NOT NULL THEN 1 ELSE 0 END) AS purchases
```

| # | Question | Answer |
|---|---|---|
| 1 | Most views / cart adds / purchases | **Oyster** (1,568) / **Lobster** (968) / **Lobster** (754) |
| 2 | Most likely to be abandoned | **Russian Caviar**: 26.3% of its cart adds are abandoned |
| 3 | Highest view-to-purchase rate | **Lobster**: 48.7% |
| 4 | Average view → cart add | **60.95%** |
| 5 | Average cart add → purchase | **75.93%** |

---

## 3️⃣ Campaigns analysis
`campaign_visits` has one row per visit (3,564 rows): `user_id`, `visit_id`, `visit_start_time`, `page_views`, `cart_adds`, `purchase`, `campaign_name`, `impression`, `click` and `cart_products` (products in the order they were added, using `GROUP_CONCAT(… ORDER BY sequence_number)`).

Campaign end dates are stored as midnight, so I compare the **visit date** with the campaign dates. Otherwise visits on a campaign's last day would be dropped.

### 💡 Insights
**1. Ad clicks are the strongest buying signal.**

| Visit group | Visits | Purchase rate | Avg cart adds |
|---|---|---|---|
| No ad impression | 2,688 | 38.7% | 1.50 |
| Saw ad, no click | 174 | 64.9% | 2.31 |
| Saw ad **and clicked** | 702 | **88.9%** | 5.72 |

**2. During every campaign, users who saw an ad bought about twice as often.**

| Campaign | Users with an impression | Purchase rate (with) | Purchase rate (without) |
|---|---|---|---|
| BOGOF - Fishing For Compliments | 66 | 61.6% | 30.9% |
| 25% Off - Living The Lux Life | 98 | 61.5% | 33.2% |
| Half Off - Treat Your Shellf(ish) | 353 | 54.5% | 28.6% |

**3. No campaign raised the overall purchase rate.** All three campaigns converted at 48–50% of visits, about the same as periods with no campaign (52.4%). BOGOF had the best ad click-through rate (86.5%).

**4. Bigger carts close more often.** Visits with 5+ products in the cart convert at **86.4%**, against 64.1% for 1–2 products.

**5. The biggest leak is at the top of the funnel.** Of 3,564 visits, 2,653 view a product, 2,510 add to cart, 2,103 reach checkout and 1,777 buy. **1,054 visits (30%) never add anything to the cart.**

## 🎯 Recommendations
1. **Show more ads.** Only about 25% of visits see an ad impression, and those visits convert far better.
2. **Judge campaigns on ad reach, not just dates.** A campaign running in the background did not lift conversion on its own.
3. **Encourage bigger baskets** with bundles and "add one more" offers, since 5+ item carts convert at 86%.
4. **Look at Russian Caviar's checkout experience**, the product with the highest abandonment.

## 🛠️ Skills used
Multi-table `JOIN`s, CTEs, conditional aggregation with `CASE WHEN`, `COUNT(DISTINCT …)`, `GROUP_CONCAT(… ORDER BY …)`, `CREATE TABLE … AS SELECT`, funnel analysis, `UNION ALL`, date-range joins.

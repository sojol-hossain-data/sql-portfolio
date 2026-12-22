# 🎯 Case Study #8 — Fresh Segments

**Solved by Md Sojol Hossain · MySQL 8.0 · ✅ Complete (December 2026)**
Case study by Danny Ma, [8 Week SQL Challenge](https://8weeksqlchallenge.com/case-study-8/).

🧠 [`solutions.sql`](solutions.sql): every query for Data Exploration and Cleansing, Interest Analysis, Segment Analysis and Index Analysis. The data (2 tables, 14,273 metric rows and 1,209 interests) is on the [case study page](https://8weeksqlchallenge.com/case-study-8/).

## 🧾 The business problem
Fresh Segments is a digital marketing agency. Clients share their customer lists, and Fresh Segments measures which **online interests** those customers engage with each month. Danny asked for an analysis of one major client: **who are its customers, which interests matter, and can the monthly numbers be trusted?**

## 🗂️ Data
| Table | Rows | What it holds |
|---|---|---|
| `interest_metrics` | 14,273 | One row per interest per month (Jul 2018 – Aug 2019): composition, index value, ranking, percentile ranking |
| `interest_map` | 1,209 | Interest name, summary, created and last-modified dates |

**Key measures:**
- `composition` = % of the client's customers who interacted with an interest that month.
- `index_value` = composition ÷ the average composition across all Fresh Segments clients, so **average composition = composition ÷ index_value**.

**Details that matter:**
- The setup script stores missing values as the text `'NULL'`, and four of its `UPDATE` lines use PostgreSQL syntax (`NULL::INTEGER`), which MySQL rejects. My first queries turn `'NULL'` text into real `NULL`s, so every answer is the same whether or not those lines ran.
- `month_year` arrives as text like `07-2018`. I converted it to a real `DATE` (`2018-07-01`) in three steps: widen the column, convert with `STR_TO_DATE`, then change the type.

---

## 1️⃣ Data exploration and cleansing
| # | Question | Answer |
|---|---|---|
| 1 | Convert `month_year` to a date | `'07-2018'` → `2018-07-01`, column type `DATE` |
| 2 | Records per month, NULLs first | **1,194** NULL rows, then 729 (Jul 2018) rising to 1,149 (Aug 2019) |
| 3 | What to do with the NULLs? | **Exclude them.** They are 8.4% of rows, have no month, and all but one have no interest either. I filter them out instead of deleting them. |
| 4 | IDs in one table but not the other | Metrics → map: **0** missing · Map → metrics: **7** interests never measured |
| 5 | Map IDs by record count | **480** interests have all 14 months; 7 have none |
| 6 | Which join? | **INNER JOIN** metrics to map: every metric ID exists in the map, so no rows are lost. Checked with `interest_id = 21246` (10 dated rows). |
| 7 | `month_year` before `created_at`? | **188** rows, but **0** when compared by month. `month_year` is always the 1st of the month, so these rows are valid. |

## 2️⃣ Interest analysis
| # | Question | Answer |
|---|---|---|
| 1 | Interests present in all months | **480** of 1,202 |
| 2 | Which `total_months` passes 90% cumulative? | **6 months** (90.85%) |
| 3 | Data removed if interests with < 6 months are dropped | **110 interests, 400 rows** (about 3% of the data) |
| 4 | Does removing them make sense? | Yes. An interest seen in 1–5 months has too little history to show a trend, and its few rankings can be one-off spikes. |
| 5 | Unique interests per month after filtering | 709 (Jul 2018) to 1,078 (Mar 2019) |

```sql
-- B2: cumulative % of interests by how many months they appear in
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics WHERE month_year IS NOT NULL
  GROUP BY interest_id
),
month_counts AS (
  SELECT total_months, COUNT(*) AS interest_count
  FROM interest_months GROUP BY total_months
)
SELECT total_months, interest_count,
       ROUND(100 * SUM(interest_count) OVER (ORDER BY total_months DESC)
                 / SUM(interest_count) OVER (), 2) AS cumulative_pct
FROM month_counts
ORDER BY total_months DESC;
```

## 3️⃣ Segment analysis (interests with 6+ months)
| # | Question | Answer |
|---|---|---|
| 1 | Top 10 by max composition | **Work Comes First Travelers 21.2** (Dec 2018), Gym Equipment Owners 18.82, Furniture Shoppers 17.44, Luxury Retail Shoppers 17.19, Luxury Boutique Hotel Researchers 15.15 … |
| 1 | Bottom 10 by max composition | Astrology Enthusiasts 1.88, Medieval History Enthusiasts 1.94, Dodge Vehicle Shoppers 1.97, Xbox Enthusiasts 2.05 … |
| 2 | Lowest average ranking (best) | **Winter Apparel Shoppers 1.00**, Fitness Activity Tracker Users 4.11, Mens Shoe Shoppers 5.93, Shoe Shoppers 9.36, Luxury Retail Researchers 11.86 |
| 3 | Largest std dev of percentile ranking | **Techies 30.18**, Entertainment Industry Decision Makers 28.97, Oregon Trip Planners 28.32, Personalized Gift Shoppers 26.24, Tampa and St Petersburg Trip Planners 25.61 |
| 4 | Min / max for those 5 | All 5 fell from the top 13–27% to the bottom 2–11%. Techies: 86.69 (Jul 2018) → 7.92 (Aug 2019). |
| 5 | Who are these customers? | Affluent professionals who travel: business travel, luxury hotels and retail, furniture, fitness. |

> **Note on C2:** many published answers include *Elite Cycling Gear Shoppers*, but it has only 5 months of data, so the 6-month filter removes it.

## 4️⃣ Index analysis
| # | Question | Answer |
|---|---|---|
| 1 | Top 10 interests by average composition each month | 142 rows (ties kept with `RANK()`); Las Vegas Trip Planners top in Jul–Aug 2018 |
| 2 | Most frequent in the monthly top 10 | **Alabama Trip Planners, Luxury Bedding Shoppers, Solar Energy Researchers** (10 months each) |
| 3 | Average of the top 10 each month | 6.04 (Jul 2018) → peak **7.07** (Oct 2018) → **2.43** (Jun 2019) |
| 4 | 3-month rolling average of the max | Matches the expected output exactly (below) |

| month_year | interest_name | max_index_composition | 3_month_moving_avg | 1_month_ago | 2_months_ago |
|---|---|---|---|---|---|
| 2018-09-01 | Work Comes First Travelers | 8.26 | 7.61 | Las Vegas Trip Planners: 7.21 | Las Vegas Trip Planners: 7.36 |
| 2018-10-01 | Work Comes First Travelers | 9.14 | 8.20 | Work Comes First Travelers: 8.26 | Las Vegas Trip Planners: 7.21 |
| 2018-11-01 | Work Comes First Travelers | 8.28 | 8.56 | Work Comes First Travelers: 9.14 | Work Comes First Travelers: 8.26 |
| 2018-12-01 | Work Comes First Travelers | 8.31 | 8.58 | Work Comes First Travelers: 8.28 | Work Comes First Travelers: 9.14 |
| 2019-01-01 | Work Comes First Travelers | 7.66 | 8.08 | Work Comes First Travelers: 8.31 | Work Comes First Travelers: 8.28 |
| 2019-02-01 | Work Comes First Travelers | 7.66 | 7.88 | Work Comes First Travelers: 7.66 | Work Comes First Travelers: 8.31 |
| 2019-03-01 | Alabama Trip Planners | 6.54 | 7.29 | Work Comes First Travelers: 7.66 | Work Comes First Travelers: 7.66 |
| 2019-04-01 | Solar Energy Researchers | 6.28 | 6.83 | Alabama Trip Planners: 6.54 | Work Comes First Travelers: 7.66 |
| 2019-05-01 | Readers of Honduran Content | 4.41 | 5.74 | Solar Energy Researchers: 6.28 | Alabama Trip Planners: 6.54 |
| 2019-06-01 | Las Vegas Trip Planners | 2.77 | 4.49 | Readers of Honduran Content: 4.41 | Solar Energy Researchers: 6.28 |
| 2019-07-01 | Las Vegas Trip Planners | 2.82 | 3.33 | Las Vegas Trip Planners: 2.77 | Readers of Honduran Content: 4.41 |
| 2019-08-01 | Cosmetics and Beauty Shoppers | 2.73 | 2.77 | Las Vegas Trip Planners: 2.82 | Las Vegas Trip Planners: 2.77 |

```sql
-- D4 core: rolling average and the previous months' leaders with window functions
ROUND(AVG(max_index_composition)
        OVER (ORDER BY month_year ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS `3_month_moving_avg`,
CONCAT(LAG(interest_name, 1) OVER (ORDER BY month_year), ': ',
       LAG(max_index_composition, 1) OVER (ORDER BY month_year))           AS `1_month_ago`
```

## 💡 Insights
1. **Check the data before trusting it.** 8.4% of rows had no month, and the setup script's NULL handling didn't run in MySQL. Cleaning first changed what could be counted.
2. **Most interests are not stable.** Only 480 of 1,202 interests appear in all 14 months; dropping those with fewer than 6 months removes just 3% of the data and makes trends fairer to compare.
3. **The client's customers are affluent travellers.** Business travel, luxury hotels and retail, furniture and fitness lead on composition, so those are the products to show them.
4. **Some segments collapse.** Techies and Oregon Trip Planners went from the top 20% to the bottom 10% within a year, so a segment's average can hide a fall.
5. **Engagement fell sharply in 2019.** The top average composition dropped from 9.14 (Oct 2018) to about 2.7 by mid-2019. That is a warning for Fresh Segments: its interest list may need refreshing, or the client's customer base may have changed.

## 🛠️ Skills used
Data cleaning (`'NULL'` text → `NULL`, `ALTER TABLE … MODIFY`, `STR_TO_DATE`), `NOT EXISTS` anti-joins, CTEs, window functions (`ROW_NUMBER`, `RANK`, `LAG`, `SUM() OVER`, rolling `AVG() OVER (ROWS BETWEEN …)`), `STDDEV_SAMP`, cumulative percentages, conditional aggregation.

-- =====================================================================
-- 8 Week SQL Challenge — Case Study #5: Data Mart
-- Solved by: Md Sojol Hossain
-- Dialect:   MySQL 8.0 (CTEs, window functions, recursive CTE)
-- How to run: run your setup script first (unchanged), then this file.
-- The raw table data_mart.weekly_sales is only READ. The one new table,
-- clean_weekly_sales, is the table Part 1 of the case study asks for.
-- Case study by Danny Ma: https://8weeksqlchallenge.com/case-study-5/
--
-- Data notes (found while exploring):
--   * week_date is text in d/m/yy format ('26/3/18'), so it must be
--     converted with STR_TO_DATE(week_date, '%d/%m/%y').
--   * Missing segments are stored as the TEXT 'null', not a real NULL.
--   * 17,117 rows covering 72 weeks, from 2018-03-26 to 2020-08-31.
--   * Every week_date is a Monday.
-- =====================================================================
USE data_mart;


-- =====================================================================
-- 1. DATA CLEANSING STEPS
-- In a single query, generate a new table clean_weekly_sales:
--   * week_date as a DATE
--   * week_number (2nd column): 1-7 Jan = 1, 8-14 Jan = 2, etc.
--   * month_number (3rd column) and calendar_year (4th column)
--   * age_band after segment: 1 = Young Adults, 2 = Middle Aged,
--     3 or 4 = Retirees
--   * demographic: C = Couples, F = Families
--   * 'null' becomes 'unknown' in segment, age_band and demographic
--   * avg_transaction = sales / transactions, rounded to 2 decimals
-- =====================================================================
DROP TABLE IF EXISTS clean_weekly_sales;
CREATE TABLE clean_weekly_sales AS
SELECT week_date,
       CEIL(DAYOFYEAR(week_date) / 7)                  AS week_number,
       MONTH(week_date)                                AS month_number,
       YEAR(week_date)                                 AS calendar_year,
       region,
       platform,
       CASE WHEN segment = 'null' THEN 'unknown' ELSE segment END AS segment,
       CASE WHEN RIGHT(segment, 1) = '1'        THEN 'Young Adults'
            WHEN RIGHT(segment, 1) = '2'        THEN 'Middle Aged'
            WHEN RIGHT(segment, 1) IN ('3','4') THEN 'Retirees'
            ELSE 'unknown' END                         AS age_band,
       CASE WHEN LEFT(segment, 1) = 'C' THEN 'Couples'
            WHEN LEFT(segment, 1) = 'F' THEN 'Families'
            ELSE 'unknown' END                         AS demographic,
       customer_type,
       transactions,
       sales,
       ROUND(sales / transactions, 2)                  AS avg_transaction
FROM (
  SELECT STR_TO_DATE(week_date, '%d/%m/%y') AS week_date,
         region, platform, segment, customer_type, transactions, sales
  FROM weekly_sales
) AS raw_rows;

-- Check the new table
SELECT * FROM clean_weekly_sales ORDER BY week_date, region LIMIT 10;


-- =====================================================================
-- 2. DATA EXPLORATION
-- =====================================================================

-- 2.1 What day of the week is used for each week_date value?
SELECT DAYNAME(week_date) AS day_of_week,
       COUNT(*)           AS rows_count
FROM clean_weekly_sales
GROUP BY DAYNAME(week_date);


-- 2.2 What range of week numbers are missing from the dataset?
-- Compare week numbers 1-53 with the ones that appear, then group the
-- missing ones into ranges (gaps-and-islands).
WITH RECURSIVE all_weeks AS (
  SELECT 1 AS week_number
  UNION ALL
  SELECT week_number + 1 FROM all_weeks WHERE week_number < 53
),
missing AS (
  SELECT a.week_number
  FROM all_weeks a
  LEFT JOIN (SELECT DISTINCT week_number FROM clean_weekly_sales) c
         ON a.week_number = c.week_number
  WHERE c.week_number IS NULL
),
grouped AS (
  SELECT week_number,
         week_number - ROW_NUMBER() OVER (ORDER BY week_number) AS grp
  FROM missing
)
SELECT MIN(week_number) AS missing_from_week,
       MAX(week_number) AS missing_to_week,
       COUNT(*)         AS weeks_missing
FROM grouped
GROUP BY grp
ORDER BY missing_from_week;


-- 2.3 How many total transactions were there for each year in the dataset?
SELECT calendar_year,
       SUM(transactions) AS total_transactions
FROM clean_weekly_sales
GROUP BY calendar_year
ORDER BY calendar_year;


-- 2.4 What is the total sales for each region for each month?
SELECT region,
       calendar_year,
       month_number,
       SUM(sales) AS total_sales
FROM clean_weekly_sales
GROUP BY region, calendar_year, month_number
ORDER BY region, calendar_year, month_number;


-- 2.5 What is the total count of transactions for each platform
SELECT platform,
       SUM(transactions) AS total_transactions
FROM clean_weekly_sales
GROUP BY platform
ORDER BY platform;


-- 2.6 What is the percentage of sales for Retail vs Shopify for each month?
SELECT calendar_year,
       month_number,
       ROUND(100 * SUM(CASE WHEN platform = 'Retail'  THEN sales ELSE 0 END) / SUM(sales), 2)
         AS retail_pct,
       ROUND(100 * SUM(CASE WHEN platform = 'Shopify' THEN sales ELSE 0 END) / SUM(sales), 2)
         AS shopify_pct
FROM clean_weekly_sales
GROUP BY calendar_year, month_number
ORDER BY calendar_year, month_number;


-- 2.7 What is the percentage of sales by demographic for each year in the
--     dataset?
SELECT calendar_year,
       ROUND(100 * SUM(CASE WHEN demographic = 'Couples'  THEN sales ELSE 0 END) / SUM(sales), 2)
         AS couples_pct,
       ROUND(100 * SUM(CASE WHEN demographic = 'Families' THEN sales ELSE 0 END) / SUM(sales), 2)
         AS families_pct,
       ROUND(100 * SUM(CASE WHEN demographic = 'unknown'  THEN sales ELSE 0 END) / SUM(sales), 2)
         AS unknown_pct
FROM clean_weekly_sales
GROUP BY calendar_year
ORDER BY calendar_year;


-- 2.8 Which age_band and demographic values contribute the most to Retail
--     sales?
SELECT age_band,
       demographic,
       SUM(sales) AS retail_sales,
       ROUND(100 * SUM(sales) / SUM(SUM(sales)) OVER (), 2) AS pct_of_retail_sales
FROM clean_weekly_sales
WHERE platform = 'Retail'
GROUP BY age_band, demographic
ORDER BY retail_sales DESC;
-- 'unknown' is the largest single group (about 41%). Among the KNOWN
-- groups, Retiree Families and Retiree Couples contribute the most.


-- 2.9 Can we use the avg_transaction column to find the average
--     transaction size for each year for Retail vs Shopify? If not - how
--     would you calculate it instead?
-- No. avg_transaction is already an average for each row, and averaging
-- averages gives every row the same weight, whether it had 20
-- transactions or 200,000. The correct average transaction size is
-- total sales / total transactions. Both are shown for comparison:
SELECT calendar_year,
       platform,
       ROUND(AVG(avg_transaction), 2)              AS avg_of_row_averages_wrong,
       ROUND(SUM(sales) / SUM(transactions), 2)    AS avg_transaction_size_correct
FROM clean_weekly_sales
GROUP BY calendar_year, platform
ORDER BY calendar_year, platform;


-- =====================================================================
-- 3. BEFORE & AFTER ANALYSIS
-- Baseline week: 2020-06-15 (start of the sustainable packaging change).
-- week_date >= 2020-06-15 is "after"; earlier week_dates are "before".
-- =====================================================================

-- 3.1 What is the total sales for the 4 weeks before and after 2020-06-15?
--     What is the growth or reduction rate in actual values and percentage
--     of sales?
WITH periods AS (
  SELECT SUM(CASE WHEN week_date >= DATE_SUB('2020-06-15', INTERVAL 4 WEEK)
                   AND week_date <  '2020-06-15' THEN sales END) AS sales_before,
         SUM(CASE WHEN week_date >= '2020-06-15'
                   AND week_date <  DATE_ADD('2020-06-15', INTERVAL 4 WEEK) THEN sales END) AS sales_after
  FROM clean_weekly_sales
)
SELECT sales_before,
       sales_after,
       sales_after - sales_before                                    AS sales_change,
       ROUND(100 * (sales_after - sales_before) / sales_before, 2)   AS pct_change
FROM periods;


-- 3.2 What about the entire 12 weeks before and after?
WITH periods AS (
  SELECT SUM(CASE WHEN week_date >= DATE_SUB('2020-06-15', INTERVAL 12 WEEK)
                   AND week_date <  '2020-06-15' THEN sales END) AS sales_before,
         SUM(CASE WHEN week_date >= '2020-06-15'
                   AND week_date <  DATE_ADD('2020-06-15', INTERVAL 12 WEEK) THEN sales END) AS sales_after
  FROM clean_weekly_sales
)
SELECT sales_before,
       sales_after,
       sales_after - sales_before                                    AS sales_change,
       ROUND(100 * (sales_after - sales_before) / sales_before, 2)   AS pct_change
FROM periods;


-- 3.3 How do the sale metrics for these 2 periods before and after compare
--     with the previous years in 2018 and 2019?
-- 2020-06-15 falls in week_number 24, so the same split is used for every
-- year: before = the weeks just before week 24, after = week 24 onwards.
-- Caution: the data starts on 2018-03-26 (week 13), so the 2018
-- "12 weeks before" total covers only 11 weeks; that is why 2018 shows a
-- +10.5% jump. Use the 4-week figures to compare 2018.
WITH yearly AS (
  SELECT calendar_year,
         SUM(CASE WHEN week_number BETWEEN 20 AND 23 THEN sales END) AS before_4w,
         SUM(CASE WHEN week_number BETWEEN 24 AND 27 THEN sales END) AS after_4w,
         SUM(CASE WHEN week_number BETWEEN 12 AND 23 THEN sales END) AS before_12w,
         SUM(CASE WHEN week_number BETWEEN 24 AND 35 THEN sales END) AS after_12w
  FROM clean_weekly_sales
  GROUP BY calendar_year
)
SELECT calendar_year,
       before_4w,
       after_4w,
       after_4w - before_4w                                        AS change_4w,
       ROUND(100 * (after_4w - before_4w) / before_4w, 2)          AS pct_change_4w,
       before_12w,
       after_12w,
       after_12w - before_12w                                      AS change_12w,
       ROUND(100 * (after_12w - before_12w) / before_12w, 2)       AS pct_change_12w
FROM yearly
ORDER BY calendar_year;


-- =====================================================================
-- KEY BUSINESS QUESTION: which platform, region, segment and customer
-- types were the most impacted by the change? (12 weeks before vs after)
-- =====================================================================
WITH tagged AS (
  SELECT *,
         CASE WHEN week_date >= DATE_SUB('2020-06-15', INTERVAL 12 WEEK)
               AND week_date <  '2020-06-15' THEN 'before'
              WHEN week_date >= '2020-06-15'
               AND week_date <  DATE_ADD('2020-06-15', INTERVAL 12 WEEK) THEN 'after'
         END AS period
  FROM clean_weekly_sales
),
by_area AS (
  SELECT 'region' AS area_type, region AS area,
         SUM(CASE WHEN period = 'before' THEN sales END) AS before_sales,
         SUM(CASE WHEN period = 'after'  THEN sales END) AS after_sales
  FROM tagged GROUP BY region
  UNION ALL
  SELECT 'platform', platform,
         SUM(CASE WHEN period = 'before' THEN sales END),
         SUM(CASE WHEN period = 'after'  THEN sales END)
  FROM tagged GROUP BY platform
  UNION ALL
  SELECT 'age_band', age_band,
         SUM(CASE WHEN period = 'before' THEN sales END),
         SUM(CASE WHEN period = 'after'  THEN sales END)
  FROM tagged GROUP BY age_band
  UNION ALL
  SELECT 'demographic', demographic,
         SUM(CASE WHEN period = 'before' THEN sales END),
         SUM(CASE WHEN period = 'after'  THEN sales END)
  FROM tagged GROUP BY demographic
  UNION ALL
  SELECT 'customer_type', customer_type,
         SUM(CASE WHEN period = 'before' THEN sales END),
         SUM(CASE WHEN period = 'after'  THEN sales END)
  FROM tagged GROUP BY customer_type
)
SELECT area_type,
       area,
       before_sales,
       after_sales,
       ROUND(100 * (after_sales - before_sales) / before_sales, 2) AS pct_change
FROM by_area
ORDER BY area_type, pct_change;

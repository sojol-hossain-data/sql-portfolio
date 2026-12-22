/* ============================================================================
   8 Week SQL Challenge - Case Study #8: Fresh Segments
   Author : Md Sojol Hossain
   Engine : MySQL 8.0 (MySQL Workbench)

   Tables : fresh_segments.interest_metrics  (monthly metrics per interest)
            fresh_segments.interest_map      (interest names and summaries)

   How to run: run the setup script first, then run each query on its own
   (put the cursor in the query and press Ctrl+Enter). Every query is
   self-contained, so they can be run in any order after Part A.

   Note about the setup script: four UPDATE lines near the end use
   PostgreSQL syntax (NULL::INTEGER, ::JSON). MySQL rejects them with
   Error 1064, so the text 'NULL' may still be stored in some columns.
   Part A below cleans that up first, so every later answer is correct
   whether or not those setup lines ran.
   ============================================================================ */

USE fresh_segments;

-- Workbench blocks UPDATE without a key column in WHERE (Error 1175).
-- This turns that check off for this session only.
SET SQL_SAFE_UPDATES = 0;


/* ============================================================================
   PART A - DATA EXPLORATION AND CLEANSING
   ============================================================================ */

-- A0. Turn the text 'NULL' into real NULL values (safe to run more than once)
UPDATE interest_metrics SET _month      = NULL WHERE _month      = 'NULL';
UPDATE interest_metrics SET _year       = NULL WHERE _year       = 'NULL';
UPDATE interest_metrics SET month_year  = NULL WHERE CAST(month_year AS CHAR) = 'NULL';
UPDATE interest_metrics SET interest_id = NULL WHERE interest_id = 'NULL';


-- A1. Change month_year to a DATE holding the first day of the month
--     Step 1: widen the column so '2018-07-01' (10 characters) fits
ALTER TABLE interest_metrics MODIFY month_year VARCHAR(10);

--     Step 2: '07-2018' -> '2018-07-01' (only rows still in MM-YYYY format)
UPDATE interest_metrics
SET month_year = STR_TO_DATE(CONCAT('01-', month_year), '%d-%m-%Y')
WHERE month_year LIKE '__-____';

--     Step 3: change the data type to DATE
ALTER TABLE interest_metrics MODIFY month_year DATE;

--     Check the result
SELECT *
FROM interest_metrics
LIMIT 10;


-- A2. Record count for each month_year, oldest first, NULL values first
SELECT
  month_year,
  COUNT(*) AS record_count
FROM interest_metrics
GROUP BY month_year
ORDER BY month_year IS NULL DESC, month_year;


-- A3. What should we do with the NULL values?
--     They are 1,194 of 14,273 rows (about 8.4%). These rows have no month,
--     and all but one also have no interest_id, so they cannot be placed in
--     time or linked to an interest. Answer: exclude them from the analysis.
--     They are filtered out with WHERE month_year IS NOT NULL in every query
--     below, so the original rows stay in the table untouched.
SELECT
  COUNT(*)                                             AS total_rows,
  SUM(month_year IS NULL)                              AS null_month_rows,
  ROUND(100 * SUM(month_year IS NULL) / COUNT(*), 2)   AS null_month_pct,
  SUM(month_year IS NULL AND interest_id IS NOT NULL)  AS null_month_with_interest
FROM interest_metrics;


-- A4. interest_id values in metrics but not in map, and the other way around
SELECT
  (SELECT COUNT(DISTINCT interest_id)
     FROM interest_metrics
    WHERE interest_id IS NOT NULL)                       AS ids_in_metrics,
  (SELECT COUNT(DISTINCT id) FROM interest_map)          AS ids_in_map,
  (SELECT COUNT(DISTINCT mt.interest_id)
     FROM interest_metrics mt
    WHERE mt.interest_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM interest_map m
                       WHERE m.id = mt.interest_id))     AS in_metrics_not_in_map,
  (SELECT COUNT(*)
     FROM interest_map m
    WHERE NOT EXISTS (SELECT 1 FROM interest_metrics mt
                       WHERE mt.interest_id = m.id))     AS in_map_not_in_metrics;


-- A5. Summarise interest_map ids by their total record count
--     (a) Record count for each id, highest first
SELECT
  m.id,
  m.interest_name,
  COUNT(mt.interest_id) AS record_count
FROM interest_map m
LEFT JOIN interest_metrics mt
  ON mt.interest_id = m.id
GROUP BY m.id, m.interest_name
ORDER BY record_count DESC, m.id;

--     (b) How many ids have each record count
SELECT
  record_count,
  COUNT(*) AS id_count
FROM (
  SELECT m.id, COUNT(mt.interest_id) AS record_count
  FROM interest_map m
  LEFT JOIN interest_metrics mt
    ON mt.interest_id = m.id
  GROUP BY m.id
) AS id_counts
GROUP BY record_count
ORDER BY record_count DESC;


-- A6. Which join? Every interest_id in metrics exists in the map (A4), so an
--     INNER JOIN from interest_metrics to interest_map keeps every metric row
--     and adds the interest details (a LEFT JOIN from metrics gives the same
--     result). Check with interest_id = 21246, all metric columns plus all map
--     columns except id. The NULL-month row is excluded, as decided in A3.
SELECT
  mt.*,
  m.interest_name,
  m.interest_summary,
  m.created_at,
  m.last_modified
FROM interest_metrics mt
INNER JOIN interest_map m
  ON m.id = mt.interest_id
WHERE mt.interest_id = 21246
  AND mt.month_year IS NOT NULL
ORDER BY mt.month_year;


-- A7. Rows where month_year is before created_at
--     month_year is always the first day of the month, while created_at has a
--     day and time. Comparing at month level shows none are really earlier,
--     so these rows are valid.
SELECT
  SUM(mt.month_year < m.created_at)                             AS before_created_at,
  SUM(mt.month_year < DATE_FORMAT(m.created_at, '%Y-%m-01'))    AS before_created_month
FROM interest_metrics mt
INNER JOIN interest_map m
  ON m.id = mt.interest_id
WHERE mt.month_year IS NOT NULL;


/* ============================================================================
   PART B - INTEREST ANALYSIS
   ============================================================================ */

-- B1. Interests present in every month_year (count, then the list)
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
)
SELECT
  (SELECT COUNT(DISTINCT month_year)
     FROM interest_metrics
    WHERE month_year IS NOT NULL)  AS months_in_dataset,
  COUNT(*)                         AS interests_in_all_months
FROM interest_months
WHERE total_months = (SELECT COUNT(DISTINCT month_year)
                        FROM interest_metrics
                       WHERE month_year IS NOT NULL);

WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
)
SELECT
  im.interest_id,
  m.interest_name
FROM interest_months im
INNER JOIN interest_map m
  ON m.id = im.interest_id
WHERE im.total_months = (SELECT COUNT(DISTINCT month_year)
                           FROM interest_metrics
                          WHERE month_year IS NOT NULL)
ORDER BY m.interest_name;


-- B2. Cumulative % of interests, starting at 14 months.
--     Which total_months value passes 90%?
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
),
month_counts AS (
  SELECT total_months, COUNT(*) AS interest_count
  FROM interest_months
  GROUP BY total_months
)
SELECT
  total_months,
  interest_count,
  ROUND(100 * SUM(interest_count) OVER (ORDER BY total_months DESC)
            / SUM(interest_count) OVER (), 2) AS cumulative_pct
FROM month_counts
ORDER BY total_months DESC;


-- B3. Data points removed if we drop interests with fewer than 6 months
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
)
SELECT
  COUNT(DISTINCT mt.interest_id) AS interests_removed,
  COUNT(*)                       AS data_points_removed
FROM interest_metrics mt
INNER JOIN interest_months im
  ON im.interest_id = mt.interest_id
WHERE mt.month_year IS NOT NULL
  AND im.total_months < 6;


-- B4. Does removing them make sense? Compare a 14-month interest with a
--     removed one. An interest seen in only 1-5 months has too little history
--     to judge its trend, and its few rankings can be one-off spikes. Removing
--     them costs about 3% of rows but makes month-to-month comparisons fairer.
--     Example: monthly rankings of a 14-month interest vs a 1-month interest.
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
),
examples AS (
  (SELECT interest_id, total_months FROM interest_months
    WHERE total_months = 14 ORDER BY CAST(interest_id AS UNSIGNED) LIMIT 1)
  UNION ALL
  (SELECT interest_id, total_months FROM interest_months
    WHERE total_months = 1  ORDER BY CAST(interest_id AS UNSIGNED) LIMIT 1)
)
SELECT
  e.total_months,
  m.interest_name,
  mt.month_year,
  mt.composition,
  mt.ranking,
  mt.percentile_ranking
FROM examples e
INNER JOIN interest_metrics mt
  ON mt.interest_id = e.interest_id
INNER JOIN interest_map m
  ON m.id = e.interest_id
WHERE mt.month_year IS NOT NULL
ORDER BY e.total_months DESC, mt.month_year;


-- B5. Unique interests per month after removing interests with < 6 months
WITH interest_months AS (
  SELECT interest_id, COUNT(DISTINCT month_year) AS total_months
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
)
SELECT
  mt.month_year,
  COUNT(DISTINCT mt.interest_id) AS unique_interests
FROM interest_metrics mt
INNER JOIN interest_months im
  ON im.interest_id = mt.interest_id
WHERE mt.month_year IS NOT NULL
  AND im.total_months >= 6
GROUP BY mt.month_year
ORDER BY mt.month_year;


/* ============================================================================
   PART C - SEGMENT ANALYSIS
   Filtered dataset = interests with at least 6 months of data
   ============================================================================ */

-- C1(a). Top 10 interests by their maximum composition (with its month)
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
),
max_comp AS (
  SELECT
    mt.interest_id,
    mt.month_year,
    mt.composition,
    ROW_NUMBER() OVER (PARTITION BY mt.interest_id
                       ORDER BY mt.composition DESC, mt.month_year) AS rn
  FROM interest_metrics mt
  INNER JOIN keep_interests k
    ON k.interest_id = mt.interest_id
  WHERE mt.month_year IS NOT NULL
)
SELECT
  mc.month_year,
  mc.interest_id,
  m.interest_name,
  mc.composition AS max_composition
FROM max_comp mc
INNER JOIN interest_map m
  ON m.id = mc.interest_id
WHERE mc.rn = 1
ORDER BY mc.composition DESC
LIMIT 10;

-- C1(b). Bottom 10 interests by their maximum composition (with its month)
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
),
max_comp AS (
  SELECT
    mt.interest_id,
    mt.month_year,
    mt.composition,
    ROW_NUMBER() OVER (PARTITION BY mt.interest_id
                       ORDER BY mt.composition DESC, mt.month_year) AS rn
  FROM interest_metrics mt
  INNER JOIN keep_interests k
    ON k.interest_id = mt.interest_id
  WHERE mt.month_year IS NOT NULL
)
SELECT
  mc.month_year,
  mc.interest_id,
  m.interest_name,
  mc.composition AS max_composition
FROM max_comp mc
INNER JOIN interest_map m
  ON m.id = mc.interest_id
WHERE mc.rn = 1
ORDER BY mc.composition ASC
LIMIT 10;


-- C2. 5 interests with the lowest average ranking (best ranked)
--     Note: some published answers list Elite Cycling Gear Shoppers here, but
--     it has only 5 months of data, so it is not in the filtered dataset.
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
)
SELECT
  mt.interest_id,
  m.interest_name,
  ROUND(AVG(mt.ranking), 2) AS avg_ranking,
  COUNT(*)                  AS months
FROM interest_metrics mt
INNER JOIN keep_interests k
  ON k.interest_id = mt.interest_id
INNER JOIN interest_map m
  ON m.id = mt.interest_id
WHERE mt.month_year IS NOT NULL
GROUP BY mt.interest_id, m.interest_name
ORDER BY AVG(mt.ranking)
LIMIT 5;


-- C3. 5 interests with the largest standard deviation of percentile_ranking
--     (sample standard deviation)
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
)
SELECT
  mt.interest_id,
  m.interest_name,
  ROUND(STDDEV_SAMP(mt.percentile_ranking), 2) AS std_percentile_ranking
FROM interest_metrics mt
INNER JOIN keep_interests k
  ON k.interest_id = mt.interest_id
INNER JOIN interest_map m
  ON m.id = mt.interest_id
WHERE mt.month_year IS NOT NULL
GROUP BY mt.interest_id, m.interest_name
ORDER BY STDDEV_SAMP(mt.percentile_ranking) DESC
LIMIT 5;


-- C4. For those 5 interests: minimum and maximum percentile_ranking and the
--     month each happened
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
),
top5_std AS (
  SELECT
    mt.interest_id,
    STDDEV_SAMP(mt.percentile_ranking) AS std_pr
  FROM interest_metrics mt
  INNER JOIN keep_interests k
    ON k.interest_id = mt.interest_id
  WHERE mt.month_year IS NOT NULL
  GROUP BY mt.interest_id
  ORDER BY STDDEV_SAMP(mt.percentile_ranking) DESC
  LIMIT 5
),
ranked AS (
  SELECT
    mt.interest_id,
    mt.month_year,
    mt.percentile_ranking,
    ROW_NUMBER() OVER (PARTITION BY mt.interest_id
                       ORDER BY mt.percentile_ranking ASC,  mt.month_year) AS rn_min,
    ROW_NUMBER() OVER (PARTITION BY mt.interest_id
                       ORDER BY mt.percentile_ranking DESC, mt.month_year) AS rn_max
  FROM interest_metrics mt
  INNER JOIN top5_std t
    ON t.interest_id = mt.interest_id
  WHERE mt.month_year IS NOT NULL
)
SELECT
  r.interest_id,
  m.interest_name,
  MAX(CASE WHEN r.rn_max = 1 THEN r.month_year END)         AS max_month,
  MAX(CASE WHEN r.rn_max = 1 THEN r.percentile_ranking END) AS max_percentile,
  MAX(CASE WHEN r.rn_min = 1 THEN r.month_year END)         AS min_month,
  MAX(CASE WHEN r.rn_min = 1 THEN r.percentile_ranking END) AS min_percentile
FROM ranked r
INNER JOIN top5_std t
  ON t.interest_id = r.interest_id
INNER JOIN interest_map m
  ON m.id = r.interest_id
GROUP BY r.interest_id, m.interest_name, t.std_pr
ORDER BY t.std_pr DESC;
--     What is happening: four of the five peaked in 2018 (Personalized Gift
--     Shoppers peaked in March 2019), and all five hit their lowest
--     percentile in 2019, falling from the top 25% to the bottom 12%.
--     Interest in these topics (tech, entertainment, trips to Oregon and
--     Tampa, personalised gifts) was seasonal or short-lived, so they are
--     not stable segments to target.


-- C5. Describing this customer segment (supporting query: interests with the
--     highest average composition in the filtered dataset)
WITH keep_interests AS (
  SELECT interest_id
  FROM interest_metrics
  WHERE month_year IS NOT NULL
  GROUP BY interest_id
  HAVING COUNT(DISTINCT month_year) >= 6
)
SELECT
  m.interest_name,
  ROUND(AVG(mt.composition), 2)        AS avg_composition,
  ROUND(AVG(mt.ranking), 1)            AS avg_ranking,
  ROUND(AVG(mt.percentile_ranking), 2) AS avg_percentile
FROM interest_metrics mt
INNER JOIN keep_interests k
  ON k.interest_id = mt.interest_id
INNER JOIN interest_map m
  ON m.id = mt.interest_id
WHERE mt.month_year IS NOT NULL
GROUP BY mt.interest_id, m.interest_name
ORDER BY AVG(mt.composition) DESC
LIMIT 10;
--     Description: the highest compositions are business travel, luxury
--     hotels and retail, home furnishing and fitness (Work Comes First
--     Travelers, Luxury Bedding Shoppers, Gym Equipment Owners, Luxury
--     Boutique Hotel Researchers). These customers look like affluent
--     professionals who travel often. Show them travel, accommodation, luxury
--     retail, furniture and fitness offers. Avoid the lowest-composition
--     interests from C1(b) (gaming, astrology, car-brand and sports-team fans)
--     and the volatile interests from C3/C4, whose rankings collapsed in 2019.


/* ============================================================================
   PART D - INDEX ANALYSIS
   average composition = ROUND(composition / index_value, 2)
   (uses all rows that have a month_year)
   ============================================================================ */

-- D1. Top 10 interests by average composition for each month
WITH avg_comp AS (
  SELECT
    mt.month_year,
    mt.interest_id,
    ROUND(mt.composition / mt.index_value, 2) AS avg_composition
  FROM interest_metrics mt
  WHERE mt.month_year IS NOT NULL
),
ranked AS (
  SELECT
    a.*,
    RANK() OVER (PARTITION BY a.month_year
                 ORDER BY a.avg_composition DESC) AS rnk
  FROM avg_comp a
)
SELECT
  r.month_year,
  r.rnk,
  m.interest_name,
  r.avg_composition
FROM ranked r
INNER JOIN interest_map m
  ON m.id = r.interest_id
WHERE r.rnk <= 10
ORDER BY r.month_year, r.rnk, m.interest_name;


-- D2. Which interest appears most often in the monthly top 10?
WITH ranked AS (
  SELECT
    mt.interest_id,
    RANK() OVER (PARTITION BY mt.month_year
                 ORDER BY ROUND(mt.composition / mt.index_value, 2) DESC) AS rnk
  FROM interest_metrics mt
  WHERE mt.month_year IS NOT NULL
),
appearances AS (
  SELECT interest_id, COUNT(*) AS times_in_top_10
  FROM ranked
  WHERE rnk <= 10
  GROUP BY interest_id
)
SELECT
  m.interest_name,
  a.times_in_top_10
FROM appearances a
INNER JOIN interest_map m
  ON m.id = a.interest_id
WHERE a.times_in_top_10 = (SELECT MAX(times_in_top_10) FROM appearances)
ORDER BY m.interest_name;


-- D3. Average of the average composition for the top 10 interests each month
WITH ranked AS (
  SELECT
    mt.month_year,
    ROUND(mt.composition / mt.index_value, 2) AS avg_composition,
    RANK() OVER (PARTITION BY mt.month_year
                 ORDER BY ROUND(mt.composition / mt.index_value, 2) DESC) AS rnk
  FROM interest_metrics mt
  WHERE mt.month_year IS NOT NULL
)
SELECT
  month_year,
  ROUND(AVG(avg_composition), 2) AS avg_of_top_10_avg_composition
FROM ranked
WHERE rnk <= 10
GROUP BY month_year
ORDER BY month_year;


-- D4. 3-month rolling average of the max average composition,
--     September 2018 to August 2019, with the previous top interests
WITH avg_comp AS (
  SELECT
    mt.month_year,
    mt.interest_id,
    ROUND(mt.composition / mt.index_value, 2) AS avg_composition,
    ROW_NUMBER() OVER (PARTITION BY mt.month_year
                       ORDER BY ROUND(mt.composition / mt.index_value, 2) DESC,
                                CAST(mt.interest_id AS UNSIGNED)) AS rn
  FROM interest_metrics mt
  WHERE mt.month_year IS NOT NULL
),
monthly_max AS (
  SELECT
    a.month_year,
    m.interest_name,
    a.avg_composition AS max_index_composition
  FROM avg_comp a
  INNER JOIN interest_map m
    ON m.id = a.interest_id
  WHERE a.rn = 1
),
rolling AS (
  SELECT
    month_year,
    interest_name,
    max_index_composition,
    ROUND(AVG(max_index_composition)
            OVER (ORDER BY month_year
                  ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS `3_month_moving_avg`,
    CONCAT(LAG(interest_name, 1) OVER (ORDER BY month_year), ': ',
           LAG(max_index_composition, 1) OVER (ORDER BY month_year)) AS `1_month_ago`,
    CONCAT(LAG(interest_name, 2) OVER (ORDER BY month_year), ': ',
           LAG(max_index_composition, 2) OVER (ORDER BY month_year)) AS `2_months_ago`
  FROM monthly_max
)
SELECT *
FROM rolling
WHERE month_year BETWEEN '2018-09-01' AND '2019-08-01'
ORDER BY month_year;


-- D5. Why might the max average composition change from month to month?
--     - Seasonality: travel interests (Las Vegas, Alabama trip planners, Work
--       Comes First Travelers) lead in the second half of 2018, then the top
--       value falls from 9.14 to about 2.7 by mid-2019.
--     - New interests are added to the map over time, and the client's
--       customer list itself changes, so each month compares a different mix.
--     Is something wrong with the business model? The sharp, steady fall in
--     2019 suggests the client's customers are engaging less with the
--     targeted content, or the interests are no longer relevant to them.
--     Fresh Segments should refresh its interest list and check whether the
--     same customers are still being measured month to month.
SELECT
  mt.month_year,
  MAX(ROUND(mt.composition / mt.index_value, 2)) AS max_avg_composition,
  COUNT(*)                                       AS interests_measured
FROM interest_metrics mt
WHERE mt.month_year IS NOT NULL
GROUP BY mt.month_year
ORDER BY mt.month_year;

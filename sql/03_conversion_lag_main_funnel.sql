-- Conversion lag: how many days pass between a buyer's FIRST page_view
-- and their FIRST purchase? The cumulative % tells us where real
-- journeys end and stitched-together journeys begin.
WITH user_lag AS (
  SELECT
    user_pseudo_id,
    TIMESTAMP_DIFF(
      TIMESTAMP_MICROS(MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END)),
      TIMESTAMP_MICROS(MIN(CASE WHEN event_name = 'page_view' THEN event_timestamp END)),
      DAY
    ) AS lag_days
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name IN ('page_view', 'purchase')
  GROUP BY user_pseudo_id
  HAVING MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END) IS NOT NULL
     AND MIN(CASE WHEN event_name = 'page_view' THEN event_timestamp END) IS NOT NULL
)
SELECT
  COUNT(*) AS total_purchasers,
  ROUND(100.0 * COUNTIF(lag_days = 0) / COUNT(*), 1) AS pct_same_day,
  ROUND(100.0 * COUNTIF(lag_days <= 1) / COUNT(*), 1) AS pct_within_1_day,
  ROUND(100.0 * COUNTIF(lag_days <= 3) / COUNT(*), 1) AS pct_within_3_days,
  ROUND(100.0 * COUNTIF(lag_days <= 7) / COUNT(*), 1) AS pct_within_7_days,
  ROUND(100.0 * COUNTIF(lag_days <= 14) / COUNT(*), 1) AS pct_within_14_days,
  ROUND(100.0 * COUNTIF(lag_days <= 30) / COUNT(*), 1) AS pct_within_30_days,
  APPROX_QUANTILES(lag_days, 100)[OFFSET(50)] AS median_lag_days
FROM user_lag
WHERE lag_days >= 0;

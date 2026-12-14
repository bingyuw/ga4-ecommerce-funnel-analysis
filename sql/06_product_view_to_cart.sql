-- Query 2: Is the view_item -> add_to_cart leak product-specific or site-wide?
CREATE TEMP TABLE product_step AS (
  WITH product_users AS (
    SELECT 
      user_pseudo_id,
      item.item_name AS item_name,
      MIN(CASE WHEN event_name = 'view_item' THEN event_timestamp END) AS first_view_ts,
      MIN(CASE WHEN event_name = 'add_to_cart' THEN event_timestamp END) AS first_cart_ts 
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
      UNNEST(items) AS item
    WHERE event_name IN ('view_item', 'add_to_cart') 
    GROUP BY user_pseudo_id,item_name
  )

SELECT
  item_name,
  COUNTIF(first_view_ts IS NOT NULL) AS viewers,
  COUNTIF(
    first_cart_ts IS NOT NULL
    AND first_cart_ts >= first_view_ts 
    AND TIMESTAMP_DIFF(TIMESTAMP_MICROS(first_cart_ts), TIMESTAMP_MICROS(first_view_ts), DAY) <= 30) AS adders_after_view
FROM product_users 
GROUP BY item_name);

-- Top 20 products by viewers
SELECT *,
  ROUND(100.0*adders_after_view/NULLIF(viewers,0),2) AS view_to_cart_pct
FROM product_step
ORDER BY viewers DESC
LIMIT 20;

-- Summary: the spread across all the products with >= 500 viewers (min/Q1/Q3/max)
WITH spread_set AS (
  SELECT
    ROUND(100.0*adders_after_view/NULLIF(viewers,0),2) AS view_to_cart_pct
  FROM product_step
  WHERE viewers >= 500
)

SELECT 
  COUNT(*) AS products_in_set,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(0)] AS min_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(1)] AS q1_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(2)] AS median_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(3)] AS q3_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(4)] AS max_pct,
FROM spread_set;


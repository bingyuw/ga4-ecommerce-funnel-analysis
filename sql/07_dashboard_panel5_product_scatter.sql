WITH item_events AS (
  SELECT event_name, item.item_name
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
  UNNEST(items) AS item
  WHERE event_name IN ('view_item', 'add_to_cart', 'purchase')
),
product_stats AS (
  SELECT item_name,
  COUNTIF(event_name = 'view_item') AS views,
  COUNTIF(event_name = 'add_to_cart') AS carts,
  COUNTIF(event_name = 'purchase') AS purchases,
  ROUND(100.0 * COUNTIF(event_name = 'add_to_cart') / NULLIF(COUNTIF(event_name = 'view_item'), 
  0), 2) AS view_to_cart_pct,
  ROUND(100.0 * COUNTIF(event_name = 'purchase') / NULLIF(COUNTIF(event_name = 'view_item'), 0), 
  2) AS view_to_purchase_pct
  FROM item_events
  GROUP BY item_name
  HAVING views >= 500
),
ranked AS (
  SELECT item_name, view_to_cart_pct, view_to_purchase_pct,
  ROW_NUMBER() OVER (ORDER BY views DESC) AS view_rank
  FROM product_stats
)

SELECT item_name, view_to_cart_pct, view_to_purchase_pct,
CASE WHEN view_rank <= 20 THEN 'Top 20 by Views' ELSE 'Other Products' END AS product_group
FROM ranked;
-- Query 1: Product view-to-purchase gap (from 2020-11-01 to 2021-01-31)
CREATE TEMP TABLE product_gap AS (
  WITH item_events AS (
    SELECT 
      event_name,
      item.item_id AS item_id,
      item.item_name AS item_name
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
      UNNEST(items) AS item 
    WHERE event_name IN ('view_item','add_to_cart','purchase') 
  )

  SELECT 
    item_name,
    COUNT(DISTINCT item_id) AS item_ids_seen,
    COUNTIF(event_name = 'view_item') AS views,
    COUNTIF(event_name = 'add_to_cart') AS add_to_carts,
    COUNTIF(event_name = 'purchase') AS purchases,
    ROUND(100.0 * COUNTIF(event_name = 'purchase') / NULLIF(COUNTIF(event_name = 'view_item'),0),2) AS view_to_purchase_pct,
    CASE 
      WHEN COUNTIF(event_name = 'view_item') >= 500 
        AND COUNTIF(event_name = 'purchase')*1.0 / NULLIF(COUNTIF(event_name = 'view_item'),0) <= 0.01
        THEN 'high views, near-zero purchases'
      WHEN COUNTIF(event_name = 'view_item') = 0
        AND COUNTIF(event_name = 'purchase') > 0
        THEN 'purchases with no views'
      ELSE ''
    END AS flag
  FROM item_events
  GROUP BY item_name);

  -- Report 1: The flagged products
  SELECT *
  FROM product_gap
  WHERE flag != ''
  ORDER BY views DESC;

  -- Report 2: Category summary (how many products fall in each group)
  -- and how much of the store's total viewing they account for
  SELECT 
    CASE WHEN flag='' THEN 'unflagged' ELSE flag END AS category,
    COUNT(*) AS products,
    SUM(views) AS total_views,
    ROUND(100.0 * SUM(views) / SUM(SUM(views)) OVER (),1) AS pct_of_all_views,
    SUM(purchases) AS total_purchases
  FROM product_gap 
  GROUP BY category
  ORDER BY total_views DESC;

-- Report 3: the headline products (top 20 by views, flagged or not)
SELECT *
FROM product_gap
ORDER BY views DESC, purchases DESC
LIMIT 20;

-- Report 3.1: top 20 products by purchases 
SELECT *
FROM product_gap
ORDER BY purchases DESC
LIMIT 20;

-- Report 3.2: top 20 products by view_to_purchase_pct
SELECT *
FROM product_gap
ORDER BY view_to_purchase_pct DESC
LIMIT 20;


-- Query 1: Distinct event types and total counts
SELECT 
  event_name,
  COUNT(*) event_count
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
GROUP BY event_name
ORDER BY event_count DESC;

-- Query 2: The Scale & Time Range
SELECT 
  COUNT(*) AS total_events,
  COUNT(DISTINCT user_pseudo_id) AS total_users,
  MIN(event_date) AS first_date,
  MAX(event_date) AS last_date
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`;

-- Query 3: The Slicers (Device & Traffic)
SELECT
  device.category AS device_type,
  traffic_source.medium AS traffic_medium,
  COUNT(DISTINCT user_pseudo_id) AS users
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
GROUP BY device_type, traffic_medium
ORDER BY users DESC;

-- Query 4: Explore the items array (Product details for 'add-to-cart' and 'purchase' items)
SELECT DISTINCT
  item.item_id,
  item.item_name,
  item.price
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_20201101`, UNNEST(items) AS item
WHERE event_name = 'add_to_cart'
ORDER BY item.price DESC 
LIMIT 10;

SELECT DISTINCT
  item.item_id,
  item.item_name,
  item.price
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_20201101`, UNNEST(items) AS item
WHERE event_name = 'purchase'
ORDER BY item.price DESC 
LIMIT 10;

-- Query 5: Unnest event_params for Purchases
SELECT 
  event_name,
  ep.key,
  ep.value.string_value,
  ep.value.int_value,
  ep.value.float_value
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_20201101`, UNNEST(event_params) AS ep
WHERE event_name = 'purchase'
  AND ep.key IN ('transaction_id', 'value', 'currency');

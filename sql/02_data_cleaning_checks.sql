-- Query 1: the transaction ID count (per purchase event):
WITH purchase_ids AS (
  SELECT 
    user_pseudo_id,
    event_timestamp,
    (SELECT ep.value.string_value FROM UNNEST(event_params) AS ep WHERE ep.key = 'transaction_id') AS tx_id_string,
    (SELECT ep.value.int_value FROM UNNEST(event_params) AS ep WHERE ep.key = 'transaction_id') tx_id_int
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'purchase'
)

SELECT 
  COUNT(*) AS total_purchase_events,
  COUNTIF(
    (tx_id_string IS NOT NULL AND tx_id_string != '')
    OR
    (tx_id_int IS NOT NULL AND tx_id_int > 0)
  ) AS purchases_with_valid_id,
  COUNTIF(
    (tx_id_string IS NULL OR tx_id_string = '')
    AND
    tx_id_int IS NULL
  ) AS purchases_missing_id
FROM purchase_ids;
 
-- Query 2: The duplicate check
WITH valid_ids AS (
  SELECT 
    ep.value.string_value AS tx_id_string,
    ep.value.int_value AS tx_id_int
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
  UNNEST(event_params) AS ep
  WHERE event_name = 'purchase' 
    AND ep.key = 'transaction_id'
    AND ((ep.value.string_value IS NOT NULL AND ep.value.string_value != '') OR (ep.value.int_value IS NOT NULL AND ep.value.int_value > 0))
)

SELECT 
  COUNT(*) AS total_unique_transactions,
  COUNTIF(times_recorded > 1) AS duplicated_transactions
FROM(
  SELECT 
    COALESCE(tx_id_string, CAST(tx_id_int AS string)) AS combined_id,
    COUNT(*) AS times_recorded
  FROM valid_ids
  GROUP BY combined_id
) AS sub;

-- Check if unique purchase events are over-counted
SELECT 
  user_pseudo_id,
  event_timestamp,
  COUNT(*) AS times_recorded
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE event_name = 'purchase'
GROUP BY user_pseudo_id, event_timestamp
HAVING COUNT(*) > 1
LIMIT 10;

-- Query 3: Traffic medium placeholder check
SELECT 
  traffic_source.medium AS traffic_medium,
  COUNT(*) AS total_events
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE traffic_source.medium IN ('(not set)','(none)','<Other>','(data deleted)')
GROUP BY traffic_medium
ORDER BY total_events DESC;

-- Test: Check the value type for transaction_id 
SELECT ep.key, ep.value.string_value, ep.value.int_value FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
UNNEST(event_params) AS ep
WHERE event_name = 'purchase' AND ep.key = 'transaction_id'
limit 1000;

# Phase 2: Data Cleaning & Decisions Log

## 1. Transaction ID Issues
- **The Problem:** While exploring the data, I found that `transaction_id` is inconsistently stored in `string_value` and `int_value`. The raw inspection query (Test: Check the value type for transaction_id, in Section 4) shows this directly — some purchases carry the ID in `string_value`, others in `int_value`. An initial duplicate check appeared to show ~412,000 duplicated transaction IDs across the dataset — but that figure was an artifact of a bug in the check query itself: a missing pair of parentheses let the `OR` condition escape its filters, so the query counted duplicated *parameter values* across all events (session IDs, engagement times, etc.), not transaction IDs. The corrected queries are in Section 4.
- **The Investigation:** I tested if these were true duplicate purchases by checking `user_pseudo_id` and `event_timestamp`. The query returned zero rows. I also re-ran the transaction ID checks with corrected queries that count at the purchase-event level: of 5,692 purchase events, 5,242 carry a valid transaction ID and 450 have none; the 5,242 valid IDs reduce to 4,918 unique transaction IDs, of which 318 are recorded more than once — repeated IDs on distinct purchase events, not duplicated events (see Section 4 for the corrected results).
- **The Decision:** The duplicate IDs are a GA4 parameter logging quirk, not actual duplicate purchases. Therefore, we will **count purchases by counting distinct `event_name = 'purchase'` rows**, rather than relying on `transaction_id`.

## 2. Traffic Source Placeholders
- **The Problem:** GA4 uses placeholder values like `(none)`, `<Other>`, and `(data deleted)` when traffic attribution fails or is blocked by privacy settings. These account for over 1.9 million events in the dataset.
- **The Decision:** We will **not drop these rows**, as doing so would artificially deflate our total traffic. However, we will group them as "Unattributed" and exclude them from the channel conversion comparison in Phase 4, as we cannot confidently attribute their behavior.

## 3. Conclusion
With these rules applied, we can trust the counts of our funnel events to accurately represent user behavior without the risk of double-counting or missing data.

---

## 4. SQL Queries Used (Revised)

### Query 1: the transaction ID count (per purchase event)
```sql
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
```

### Query 2: The duplicate check
```sql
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
```

### Check if unique purchase events are over-counted
```sql
SELECT 
  user_pseudo_id,
  event_timestamp,
  COUNT(*) AS times_recorded
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE event_name = 'purchase'
GROUP BY user_pseudo_id, event_timestamp
HAVING COUNT(*) > 1
LIMIT 10;
```

### Query 3: Traffic medium placeholder check
```sql
SELECT 
  traffic_source.medium AS traffic_medium,
  COUNT(*) AS total_events
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE traffic_source.medium IN ('(not set)','(none)','<Other>','(data deleted)')
GROUP BY traffic_medium
ORDER BY total_events DESC;
```

### Test: Check the value type for transaction_id
```sql
SELECT ep.key, ep.value.string_value, ep.value.int_value FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
UNNEST(event_params) AS ep
WHERE event_name = 'purchase' AND ep.key = 'transaction_id'
limit 1000;
```

### Corrected Results
- Total purchase events: **5,692**
- Duplicate purchase events (same user + timestamp): **0** — verified, the follow-up query returns no rows
- Purchases with valid transaction ID: **5,242**
- Purchases missing transaction ID: **450**
- Check: 5,242 + 450 = 5,692 = total purchase events ✓ (the corrected Query 1 breakdown reconciles exactly)
- Unique transaction IDs among purchases with a valid ID: **4,918**
- Duplicated transaction IDs (recorded more than once): **318** — the corrected figure, replacing the incorrect ~412,000 produced by the original buggy query. Consistency check: 5,242 valid-ID purchases − 4,918 unique IDs = 324 repeat appearances, spread across the 318 duplicated IDs ✓

# Phase 1: Exploration Notes

## 1. Dataset Scale & Coverage
- **Total Events:** 4,295,584
- **Total Unique Users:** 270,154
- **Date Range:** 2020-11-01 to 2021-01-31 (92 days)

## 2. Event Names & Counts
I queried all 92 days to find distinct event types. There are 17 events in total. The top events are `page_view` (1,350,428) and `user_engagement` (1,058,721).

Based on the event list, I have mapped out the two funnels we will analyze:

**Main funnel (5 steps, user acquisition → purchase):**
`page_view` (1,350,428) → `view_item` (386,068) → `add_to_cart` (58,543) → `begin_checkout` (38,757) → `purchase` (5,692)

**Checkout sub-funnel (4 steps, drill-down inside checkout):**
`begin_checkout` (38,757) → `add_shipping_info` (19,722) → `add_payment_info` (13,899) → `purchase` (5,692)

## 3. Device & Traffic Distribution
- **Devices:** Desktop is the highest traffic source (65,498 users via organic), followed closely by Mobile (45,165 users via organic).
- **Traffic Mediums:** Organic, (none), and referral are the top three.
- **Data Issue Found:** There are `(data deleted)` and `<Other>` values in the traffic medium. This is a known GA4 placeholder issue that we must handle in Phase 2.

## 4. Field Map (Columns to Watch)
- `event_date`: The day the event happened.
- `event_name`: The action the user took.
- `user_pseudo_id`: The anonymous ID of the user.
- `event_params`: Nested array containing transaction IDs, revenue values, and payment types.
- `device.category`: Mobile, desktop, or tablet.
- `traffic_source.medium`: Organic, cpc, referral, (none), etc.
- `items`: Nested array containing product details (`item_id`, `item_name`, `price`).

## 5. Nested Data Unpacking (UNNEST) Findings
- **`items` array:** Successfully unpacked to view product details for both `add_to_cart` and `purchase` events — distinct items, top 10 by price for each event. Products are real Google merchandise (e.g., "Google Infant Hero Onesie Grey") with prices stored as floats.
- **`event_params` array:** Unpacked for `purchase` events.
- **Critical Finding:** The `transaction_id` key is present, but the `string_value` is often `null`. However, the ID is actually stored in the `int_value` column (e.g., `2260368449`). The revenue `value` is stored in `int_value` or `float_value`, and `currency` is in `string_value` (USD).

---

## 6. SQL Queries Used

### Query 1: Distinct event types and total counts
```sql
SELECT 
  event_name,
  COUNT(*) event_count
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
GROUP BY event_name
ORDER BY event_count DESC;
```

### Query 2: The Scale & Time Range
```sql
SELECT 
  COUNT(*) AS total_events,
  COUNT(DISTINCT user_pseudo_id) AS total_users,
  MIN(event_date) AS first_date,
  MAX(event_date) AS last_date
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`;
```

### Query 3: The Slicers (Device & Traffic)
```sql
SELECT
  device.category AS device_type,
  traffic_source.medium AS traffic_medium,
  COUNT(DISTINCT user_pseudo_id) AS users
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
GROUP BY device_type, traffic_medium
ORDER BY users DESC;
```

### Query 4: Explore the items array (Product details for 'add-to-cart' and 'purchase' items)
```sql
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
```

### Query 5: Unnest event_params for Purchases
```sql
SELECT 
  event_name,
  ep.key,
  ep.value.string_value,
  ep.value.int_value,
  ep.value.float_value
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_20201101`, UNNEST(event_params) AS ep
WHERE event_name = 'purchase'
  AND ep.key IN ('transaction_id', 'value', 'currency');
```

# Phase 4: Slicing the Funnel — Channel & Device

## 1. Objective
Phase 3 found *where* the store loses shoppers. Phase 4 asks *who* loses most: we re-run the same funnel for each device group and each channel group, to find who has the friction, and at which step.

## 2. Methodology Note
- Same funnel definition as Phase 3: **conditional (ordered) steps, 30-day conversion window from first `page_view`, counted per user.** Only the grouping changes.
- **Label rule:** each user is labeled by their *entry* — the device (or traffic medium) of their **first `page_view`** — because one user can appear on multiple devices and arrive through multiple channels. One user, one label, one funnel.
- **Device population:** everyone (device is recorded for all users).
- **Channel population:** real mediums only. Users whose entry medium is a placeholder — `(none)`, `<Other>`, `(data deleted)`, `(not set)` — are the Phase 2 "Unattributed" group and are excluded from the channel comparison only. That was **113,925 of 269,792 entrants (42.2%)**.
- Verification: device groups sum back exactly to the Phase 3 funnel at every step (269,792 → 60,503 → 10,674 → 3,971 → 2,202). Channel step counts fall within every channel, and Step 1 sums to 269,792 − 113,925 Unattributed = 155,867.

## 3. Device Results

| Step | Desktop Users | Desktop % | Mobile Users | Mobile % | Tablet Users | Tablet % |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| page_view | 156,694 | 100.0% | 107,032 | 100.0% | 6,066 | 100.0% |
| view_item | 35,247 | 22.49% | 23,878 | 22.31% | 1,378 | 22.72% |
| add_to_cart | 6,187 | 17.55% | 4,257 | 17.83% | 230 | 16.69% |
| begin_checkout | 2,289 | 37.0% | 1,598 | 37.54% | 84 | 36.52% |
| purchase | 1,254 | 54.78% | 901 | 56.38% | 47 | 55.95% |
| **Overall conversion** | **0.80%** | | **0.84%** | | **0.77%** | |

**Key Finding:** The devices do not separate at any step. Every step conversion rate is within about one percentage point across desktop, mobile, and tablet, and mobile's overall conversion (0.84%) is marginally *higher* than desktop's (0.80%). The common assumption that "mobile converts worse" does not hold in this data. The friction is device-independent: **fix the funnel for everyone, not a mobile-only project.** (Tablet's group is small — 6,066 users — so its rates are the noisiest and should not be over-read.)

## 4. Channel Results

| Step | CPC Users | CPC % | Organic Users | Organic % | Referral Users | Referral % |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| page_view | 14,276 | 100.0% | 101,667 | 100.0% | 39,924 | 100.0% |
| view_item | 3,100 | 21.71% | 22,464 | 22.1% | 9,273 | 23.23% |
| add_to_cart | 510 | 16.45% | 3,843 | 17.11% | 1,629 | 17.57% |
| begin_checkout | 192 | 37.65% | 1,426 | 37.11% | 612 | 37.57% |
| purchase | 111 | 57.81% | 797 | 55.89% | 345 | 56.37% |
| **Overall conversion** | **0.78%** | | **0.78%** | | **0.86%** | |

**Key Finding:** Referral brings the best-converting visitors (0.86% end-to-end) and also leads slightly at the early steps (23.23% view_item, 17.57% add_to_cart). CPC — the paid channel — converts at 0.78%, **no better than free organic traffic (0.78%)**: the store pays for clicks that buy at the same rate as visitors who arrive for free. Separately, the largest entry group of all is invisible: 42.2% of entrants are Unattributed, which limits how much of the store's traffic this comparison can judge.

## 5. Conclusion
Phase 3's two leaks — `view_item` → `add_to_cart` (≈17–18% convert) and the start of checkout — appear in **every** device group and **every** channel at nearly the same rates. The friction is a property of the funnel itself, not of one segment. Recommendations should target the product page's add-to-cart step and the checkout entry for all users, and channel budget questions (especially paid CPC, which converts like free traffic) should be judged on end-to-end conversion, not visit volume.

## 6. SQL

The exact queries as run, copied verbatim from the run files.

### Device funnel — 04_funnel_by_device.sql

```sql
-- Phase 4: funnel by device
WITH user_step_times AS (
  SELECT 
    user_pseudo_id,
    MIN(CASE WHEN event_name = 'page_view' THEN event_timestamp END) AS t_page_view,
    MIN(CASE WHEN event_name = 'view_item' THEN event_timestamp END) AS t_view_item,
    MIN(CASE WHEN event_name = 'add_to_cart' THEN event_timestamp END) AS t_add_to_cart,
    MIN(CASE WHEN event_name = 'begin_checkout' THEN event_timestamp END) AS t_begin_checkout,
    MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END) AS t_purchase
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name IN ('page_view','view_item','add_to_cart','begin_checkout','purchase')
  GROUP BY user_pseudo_id
)
,
entry_device AS (
  SELECT 
    user_pseudo_id,
    device.category AS device_category
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'page_view'
  QUALIFY ROW_NUMBER()OVER(PARTITION BY user_pseudo_id ORDER BY event_timestamp) = 1
)
,
labeled_users AS (
  SELECT s.*, d.device_category
  FROM user_step_times s
  JOIN entry_device d
  ON s.user_pseudo_id = d.user_pseudo_id
)
,
device_funnel AS (
  SELECT 
    device_category,
    COUNTIF(t_page_view IS NOT NULL) AS page_view_users,

    COUNTIF(
      t_view_item IS NOT NULL 
      AND t_page_view < t_view_item 
      AND t_view_item - t_page_view <= 30 * 24 * 3600 * 1000000) AS view_item_users,

    COUNTIF(
      t_add_to_cart IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_add_to_cart - t_page_view <= 30 * 24 * 3600 * 1000000) AS add_to_cart_users,

    COUNTIF(
      t_begin_checkout IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_begin_checkout > t_add_to_cart
      AND t_begin_checkout - t_page_view <= 30 * 24 * 3600 * 1000000) AS begin_checkout_users,

    COUNTIF(
      t_purchase IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_begin_checkout > t_add_to_cart
      AND t_purchase > t_begin_checkout
      AND t_purchase - t_page_view <= 30 * 24 * 3600 * 1000000) AS purchase_users

  FROM labeled_users
  GROUP BY device_category
)
,
funnel_breakdown AS (
  SELECT device_category, 1 AS step_order, 'page_view' AS funnel_step, page_view_users AS user_count FROM device_funnel 
  UNION ALL
  SELECT device_category, 2, 'view_item', view_item_users FROM device_funnel 
  UNION ALL
  SELECT device_category, 3, 'add_to_cart', add_to_cart_users FROM device_funnel 
  UNION ALL 
  SELECT device_category, 4, 'begin_checkout', begin_checkout_users FROM device_funnel 
  UNION ALL 
  SELECT device_category, 5, 'purchase', purchase_users FROM device_funnel 
)
SELECT *,
  COALESCE(ROUND(user_count*100.0/LAG(user_count)OVER(PARTITION BY device_category ORDER BY step_order),2),100.0) AS step_conversion_pct
FROM funnel_breakdown
ORDER BY device_category, step_order

```

### Channel funnel — 04_funnel_by_channel.sql

```sql
-- Phase 4: Funnel by channel (traffic_source.medium)

WITH user_step_times AS (
  SELECT
    user_pseudo_id,
    MIN(CASE WHEN event_name = 'page_view' THEN event_timestamp END) AS t_page_view,
    MIN(CASE WHEN event_name = 'view_item' THEN event_timestamp END) AS t_view_item,
    MIN(CASE WHEN event_name = 'add_to_cart' THEN event_timestamp END) AS t_add_to_cart,
    MIN(CASE WHEN event_name = 'begin_checkout' THEN event_timestamp END) AS t_begin_checkout,
    MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END) AS t_purchase
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name IN ('page_view','view_item','add_to_cart','begin_checkout','purchase')
  GROUP BY user_pseudo_id
),
entry_channel AS (
  SELECT
    user_pseudo_id,
    traffic_source.medium AS channel
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'page_view'
  QUALIFY ROW_NUMBER() OVER (PARTITION BY user_pseudo_id ORDER BY event_timestamp) = 1
),
labeled_users AS (
  SELECT s.*, d.channel
  FROM user_step_times AS s
  JOIN entry_channel AS d USING (user_pseudo_id)
  WHERE d.channel NOT IN ('(none)', '<Other>', '(data deleted)', '(not set)')
),
channel_funnel AS (
  SELECT
    channel,
    COUNTIF(t_page_view IS NOT NULL) AS page_view_users,
    
    COUNTIF(t_view_item IS NOT NULL
      AND t_view_item > t_page_view
      AND t_view_item - t_page_view <= 30 * 24 * 3600 * 1000000) AS view_item_users,

    COUNTIF(t_add_to_cart IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_add_to_cart - t_page_view <= 30 * 24 * 3600 * 1000000) AS add_to_cart_users,

    COUNTIF(t_begin_checkout IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_begin_checkout > t_add_to_cart
      AND t_begin_checkout - t_page_view <= 30 * 24 * 3600 * 1000000) AS begin_checkout_users,

    COUNTIF(t_purchase IS NOT NULL
      AND t_view_item > t_page_view
      AND t_add_to_cart > t_view_item
      AND t_begin_checkout > t_add_to_cart
      AND t_purchase > t_begin_checkout
      AND t_purchase - t_page_view <= 30 * 24 * 3600 * 1000000) AS purchase_users

  FROM labeled_users
  GROUP BY channel
),
funnel_breakdown AS (
  SELECT channel, 1 AS step_order, 'page_view' AS funnel_step, page_view_users AS user_count FROM channel_funnel
  UNION ALL
  SELECT channel, 2, 'view_item', view_item_users FROM channel_funnel
  UNION ALL
  SELECT channel, 3, 'add_to_cart', add_to_cart_users FROM channel_funnel
  UNION ALL
  SELECT channel, 4, 'begin_checkout', begin_checkout_users FROM channel_funnel
  UNION ALL
  SELECT channel, 5, 'purchase', purchase_users FROM channel_funnel
)

SELECT
  channel, step_order, funnel_step, user_count,
  COALESCE(ROUND(user_count*100.0/LAG(user_count) OVER (PARTITION BY channel ORDER BY step_order),2),100.0) AS step_conversion_pct
FROM funnel_breakdown
ORDER BY channel, step_order;

```

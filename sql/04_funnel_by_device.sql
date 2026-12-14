-- ============================================================
-- Phase 4: Funnel by Device
-- Question: does the funnel leak differently by device?
--
-- Method: the SAME funnel as Phase 3 Query 1 (ordered steps,
-- 30-day window from first page_view, counted per user),
-- run separately for each entry device.
--
-- Entry-device rule: each user is labeled with the device of
-- their FIRST page_view (the device they entered the store on),
-- because one user can appear on more than one device.
--
-- Population: ALL users. Device is recorded for everyone, so
-- the Phase 2 "Unattributed" exclusion does NOT apply here —
-- it applies only to the channel analysis.
-- ============================================================

WITH user_step_times AS (
  -- One row per user: the FIRST time they performed each step (same as Phase 3)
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
entry_device AS (
  -- One row per user: the device on their earliest page_view.
  -- ROW_NUMBER() numbers each user's page_views in time order;
  -- QUALIFY keeps only row number 1 = the first one.
  SELECT
    user_pseudo_id,
    device.category AS device_category
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'page_view'
  QUALIFY ROW_NUMBER() OVER (PARTITION BY user_pseudo_id ORDER BY event_timestamp) = 1
),
labeled_users AS (
  SELECT s.*, d.device_category
  FROM user_step_times AS s
  JOIN entry_device AS d USING (user_pseudo_id)
),
device_funnel AS (
  -- The Phase 3 chain (ordered + 30-day window), run per device group
  SELECT
    device_category,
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
  GROUP BY device_category
),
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
SELECT
  device_category, step_order, funnel_step, user_count,
  COALESCE(ROUND(user_count*100.0/LAG(user_count) OVER (PARTITION BY device_category ORDER BY step_order),2),100.0) AS step_conversion_pct
FROM funnel_breakdown
ORDER BY device_category, step_order;

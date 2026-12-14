-- ============================================================
-- Phase 4: Funnel by Channel (traffic_source.medium)
-- Question: which arrival door converts best?
--
-- Method: the SAME funnel as Phase 3 Query 1 (ordered steps,
-- 30-day window from first page_view, counted per user),
-- run separately for each channel.
--
-- Entry-channel rule: each user is labeled with the medium of
-- their FIRST page_view (the door they entered through),
-- because one user can arrive through more than one channel.
-- This mirrors the entry-device rule in 04_funnel_by_device.sql.
--
-- Population: REAL mediums only (organic, cpc, referral, ...).
-- Users whose first page_view carried an "Unattributed"
-- placeholder medium -- (none), <Other>, (data deleted),
-- (not set) -- sit OUT of this comparison. We can't rank an
-- arrival door we can't identify, and a placeholder is not a
-- real channel. This is the same rule from Phase 2; it applies
-- ONLY to the channel analysis. (Device keeps everyone.)
--
-- Note: '(not set)' is in the exclusion list even though the
-- Phase 2 decision text names only the other three, because his
-- own Phase 2 Query 3 (the traffic-medium placeholder check in
-- 02_data_cleaning_notes.md) tests all four together:
-- WHERE traffic_source.medium IN ('(not set)','(none)',
-- '<Other>','(data deleted)'). '(not set)' is GA4's way of
-- saying "we don't know the medium" -- including it keeps one
-- junk bucket from sneaking into the channel ranking.
--
-- Consequence for the proof checks: unlike the device file,
-- the step-1 counts here do NOT sum to the Phase 3 total
-- (269,792). They sum to 269,792 MINUS the users whose first
-- page_view was Unattributed. The checks that still must hold:
-- within each channel, counts fall at every step.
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
entry_channel AS (
  -- One row per user: the medium on their earliest page_view.
  -- ROW_NUMBER() numbers each user's page_views in time order;
  -- QUALIFY keeps only row number 1 = the first one.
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
  -- Real mediums only: the Unattributed placeholders sit out
  -- THIS comparison (they stay in the device analysis).
  -- The list matches the Phase 2 placeholder check:
  -- ('(not set)','(none)','<Other>','(data deleted)').
  WHERE d.channel NOT IN ('(none)', '<Other>', '(data deleted)', '(not set)')
),
channel_funnel AS (
  -- The Phase 3 chain (ordered + 30-day window), run per channel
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

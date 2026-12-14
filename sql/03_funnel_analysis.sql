-- Query 1: Main funnel analysis (ordered + 30-day conversion window)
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
conditional_funnel AS (
  SELECT COUNTIF(t_page_view IS NOT NULL) AS page_view_users,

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

  FROM user_step_times
)
,
funnel_breakdown AS (
  SELECT 1 AS step_order, 'page_view' AS funnel_step, page_view_users AS user_count FROM conditional_funnel
  UNION ALL 
  SELECT 2, 'view_item', view_item_users FROM conditional_funnel
  UNION ALL
  SELECT 3, 'add_to_cart', add_to_cart_users FROM conditional_funnel
  UNION ALL
  SELECT 4, 'begin_checkout', begin_checkout_users FROM conditional_funnel
  UNION ALL
  SELECT 5, 'purchase', purchase_users FROM conditional_funnel
)

SELECT step_order, funnel_step, user_count,
COALESCE(ROUND(user_count*100.0/LAG(user_count)OVER(ORDER BY step_order),2),100.0) AS step_conversion_pct
FROM funnel_breakdown
ORDER BY step_order;

-- Query 2: Sub-funnel analysis (ordered + session as conversion window)

WITH checkout_events AS (
  SELECT 
    user_pseudo_id,
    (SELECT ep.value.int_value 
    FROM UNNEST(event_params) AS ep
    WHERE ep.key = 'ga_session_id' 
    ) AS session_id,
    event_name,
    event_timestamp
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name IN ('begin_checkout','add_shipping_info','add_payment_info','purchase')
  )
,
session_steps AS (
  SELECT
    user_pseudo_id,
    session_id,
    MIN(CASE WHEN event_name = 'begin_checkout' THEN event_timestamp END) AS t_checkout,
    MIN(CASE WHEN event_name = 'add_shipping_info' THEN event_timestamp END) AS t_shipping,
    MIN(CASE WHEN event_name = 'add_payment_info' THEN event_timestamp END) AS t_payment,
    MIN(CASE WHEN event_name = 'purchase' THEN event_timestamp END) AS t_purchase
  FROM checkout_events
  GROUP BY user_pseudo_id, session_id
)
,
session_funnel AS (
  SELECT
    COUNTIF(t_checkout IS NOT NULL) AS begin_checkout_sessions,
    COUNTIF(t_shipping IS NOT NULL
      AND t_shipping > t_checkout) AS add_shipping_sessions,
    COUNTIF(t_payment IS NOT NULL
      AND t_shipping > t_checkout
      AND t_payment > t_shipping) AS add_payment_sessions,
    COUNTIF(t_purchase IS NOT NULL
      AND t_shipping > t_checkout
      AND t_payment > t_shipping
      AND t_purchase > t_payment) AS purchase_sessions
  FROM session_steps
)
,
sub_funnel_breakdown AS (
  SELECT 1 AS step_order, 'begin_checkout' AS sub_funnel_step, begin_checkout_sessions AS session_count FROM session_funnel
  UNION ALL
  SELECT 2, 'add_shipping_info', add_shipping_sessions FROM session_funnel
  UNION ALL
  SELECT 3, 'add_payment_info', add_payment_sessions FROM session_funnel
  UNION ALL
  SELECT 4, 'purchase', purchase_sessions FROM session_funnel
)

SELECT step_order, sub_funnel_step, session_count,
COALESCE(ROUND(session_count*100.0/LAG(session_count) OVER (ORDER BY step_order),2),100.0) AS step_conversion_pct
FROM sub_funnel_breakdown
ORDER BY step_order;


# Phase 3: Funnel Analysis

## 1. Objective
To identify the step in the purchase journey where the store loses the most potential buyers. We analyze two funnels using a **strict conditional methodology** (events must happen in chronological order) to ensure accuracy:
1. **Main Funnel:** Tracks users through the 5 core steps within a 30-day conversion window.
2. **Checkout Sub-Funnel:** Tracks sessions through the checkout steps (drill-down for high-intent buyers).

## 2. Methodology Note: Conditional vs. Unconditional Funnels
This project uses a **Conditional (Ordered) Funnel**. A user is only counted at Step 3 if they fired the event for Step 1 and Step 2 *before* it chronologically (using `event_timestamp`). This prevents users who land directly on a checkout page from artificially inflating the top of the funnel.
*   **Main Funnel Window:** 30 days.
*   **Sub-Funnel Window:** Single Session (using `ga_session_id`).

## 3. Main Funnel Results
| Step Order | Funnel Step | Users | Step Conversion Rate |
| :--- | :--- | :--- | :--- |
| 1 | page_view | 269,792 | 100.0% |
| 2 | view_item | 60,503 | 22.43% |
| 3 | add_to_cart | 10,674 | 17.64% |
| 4 | begin_checkout | 3,971 | 37.2% |
| 5 | purchase | 2,202 | 55.45% |

**Key Finding:** The biggest volume leak is between `view_item` and `add_to_cart`. Only 17.64% of users who view a product actually add it to their cart. The store has a severe "Add to Cart" friction problem, losing over 82% of interested shoppers at this step.

## 4. Checkout Sub-Funnel Results
| Step Order | Funnel Step | Sessions | Step Conversion Rate |
| :--- | :--- | :--- | :--- |
| 1 | begin_checkout | 11,106 | 100.0% |
| 2 | add_shipping_info | 4,242 | 38.2% |
| 3 | add_payment_info | 2,221 | 52.36% |
| 4 | purchase | 1,490 | 67.09% |

**Key Finding:** Inside the checkout process, there is massive friction immediately after starting checkout. **61.8% of sessions drop off between `begin_checkout` and `add_shipping_info`**. Users are clicking "Checkout" and then abandoning before they even enter their shipping details (potentially due to forced account creation or unexpected shipping costs being displayed).

## 5. SQL Queries Used

### Query 1: Main Funnel Analysis (Ordered + 30-day conversion window)
```sql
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
```

### Query 2: Sub-Funnel Analysis (Ordered + Session as conversion window)
```sql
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
```

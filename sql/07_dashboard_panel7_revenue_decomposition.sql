-- Query 3: Monthly revenue decomposition (Nov 2020 - Jan 2021)
-- -- Step 0: revenue coverage check, per month 
-- WITH purchase_rev AS (
--   SELECT
--     SUBSTR(event_date, 1, 6) AS month,
--     (SELECT 
--       COALESCE(CAST(ep.value.int_value AS FLOAT64), ep.value.double_value,ep.value.float_value)
--     FROM UNNEST(event_params) AS ep 
--     WHERE ep.key = 'value') AS revenue
--   FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
--   WHERE event_name = 'purchase' AND event_date BETWEEN '20201101' AND '20210131'
-- )

-- SELECT 
--   month,
--   COUNT(*) AS purchase_events,
--   COUNTIF(revenue IS NOT NULL) AS events_with_value,
--   ROUND(100.0*COUNTIF(revenue IS NOT NULL)/COUNT(*), 1) AS pct_with_value,
--   ROUND(SUM(revenue),2) AS total_revenue 
-- FROM purchase_rev
-- GROUP BY month
-- ORDER BY month;

-- Step 1: monthly factors
CREATE TEMP TABLE monthly_factors AS (
  WITH monthly_purchases AS (
    SELECT
      SUBSTR(event_date, 1, 6) AS month,
      user_pseudo_id,
      (SELECT 
        COALESCE(CAST(ep.value.int_value AS FLOAT64), ep.value.double_value,ep.value.float_value)
      FROM UNNEST(event_params) AS ep 
      WHERE ep.key = 'value') AS revenue
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
    WHERE event_name = 'purchase' AND event_date BETWEEN '20201101' AND '20210131'
  ),
  monthly_buyers AS (
    SELECT 
      month,
      COUNT(DISTINCT user_pseudo_id) AS purchasers,
      COUNT(*) AS orders,
      SUM(revenue) AS revenue
    FROM monthly_purchases 
    GROUP BY month
  ),
  monthly_users AS (
    SELECT 
      SUBSTR(event_date, 1, 6) AS month,
      COUNT(DISTINCT user_pseudo_id) AS users,
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
    WHERE event_date BETWEEN '20201101' AND '20210131'
    GROUP BY month
  )

SELECT 
  mu.month,
  mu.users,
  mb.purchasers AS buyers,
  ROUND(100.0*mb.purchasers/mu.users, 2) AS buyer_share_pct,
  mb.orders,
  ROUND(mb.revenue,2) AS revenue,
  ROUND(mb.revenue/mb.purchasers, 2) AS revenue_per_buyer,
  ROUND(mb.revenue/mb.orders,2) AS avg_order_value
FROM monthly_users AS mu
JOIN monthly_buyers AS mb
ON mu.month = mb.month
);

-- SELECT *
-- FROM monthly_factors
-- ORDER BY month;

-- Step 2: month-over-month change
SELECT 
  month,
  ROUND(
    (users - LAG(users)OVER(ORDER BY month))*100.0/LAG(users)OVER(ORDER BY month),2
  ) AS MoM_users_change,
  ROUND(
    (buyers - LAG(buyers)OVER(ORDER BY month))*100.0/LAG(buyers)OVER(ORDER BY month),2
  ) AS MoM_buyers_change,
  ROUND(
    (buyer_share_pct - LAG(buyer_share_pct)OVER(ORDER BY month))*100.0/LAG(buyer_share_pct)OVER(ORDER BY month),2
  ) AS MoM_buyer_share_pct_change,
  ROUND(
    (orders - LAG(orders)OVER(ORDER BY month))*100.0/LAG(orders)OVER(ORDER BY month),2
  ) AS MoM_orders_change,
  ROUND(
    (revenue - LAG(revenue)OVER(ORDER BY month))*100.0/LAG(revenue)OVER(ORDER BY month),2
  ) AS MoM_revenue_change,
  ROUND(
    (revenue_per_buyer - LAG(revenue_per_buyer)OVER(ORDER BY month))*100.0/LAG(revenue_per_buyer)OVER(ORDER BY month),2
  ) AS MoM_revenue_per_buyer_change,
  ROUND(
    (avg_order_value - LAG(avg_order_value)OVER(ORDER BY month))*100.0/LAG(avg_order_value)OVER(ORDER BY month),2
    ) AS MoM_avg_order_value
FROM monthly_factors
ORDER BY month;



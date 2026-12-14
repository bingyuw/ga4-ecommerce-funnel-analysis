# Phase 6 — Product & Revenue Analysis

**Question:** Phases 3–5 located the funnel leak (view_item → add_to_cart) and showed the audience rarely returns. Phase 6 asks where the leak lives at product level — is it the same products everywhere, or a few broken ones? — and what actually moved revenue month to month.

**Data:** `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`, 2020-11-01 to 2021-01-31. Queries: `06_product_gaps.sql` (Query 1), `06_product_view_to_cart.sql` (Query 2), `06_revenue_decomposition.sql` (Query 3).

## Design

**Products are grouped by `item_name`, not `item_id` — a forced change.** A first run grouped by `item_id` produced nonsense: 327 products held 99.2% of all views with zero purchases, while 805 other products held every purchase with zero views. The cause: view and cart events carry SKU-style item IDs (`GGOEGXXX1344`) while purchase events carry numeric IDs (`9195032`) for the same products — sometimes several IDs per product (`item_ids_seen` runs as high as 13, kept in the output as evidence). `item_name` is the stable key across event types, so all three queries group by it.

**Query 1 — product view-to-purchase gap.** Per product: view, add_to_cart and purchase counts over the full window (counts are item appearances in events, not users). Two flags: *high views, near-zero purchases* (views ≥ 500 and purchases/views ≤ 1%) and *purchases with no views* (views = 0, purchases > 0). Five reports: the flagged list, a category summary, and the top-20 lists by views, by purchases, and by view-to-purchase rate.

**Query 2 — is the view → cart leak product-specific or site-wide?** Per user and product: first view, then first add_to_cart on or after it within 30 days (the Phase 3 window logic, anchored on the product view). Per product: the share of viewers who added. The spread (min / Q1 / median / Q3 / max) is computed over the 290 products with ≥ 500 viewers, so every percentage rests on a real base; the top 20 by viewers is shown as detail.

**Query 3 — revenue decomposition.** Monthly, on one identity that holds exactly:

> Revenue = Users × (Buyers / Users) × (Revenue / Buyers)

Each calendar month stands alone: a user active in two months counts in both, and "buyers" are the month's distinct purchasers. The middle factor is a share of people — deliberately *not* called conversion, which in this project means the Phase 3 funnel. True average order value (revenue / orders) is printed for reference but kept out of the identity: inside it, the middle factor would have to become orders/users, mixing "how many people buy" with "how often buyers reorder." Step 0 is a trust check run before any revenue number is used: how many purchase events actually carry a `value`. Step 1 builds the monthly factors. Step 2 shows the month-over-month percentage change of every Step 1 column — (this month − last month) × 100 / last month; November is the baseline (no previous month, so NULL).

## Results

### Query 1 — category summary

| Category | Products | Total views | % of all views | Total purchases |
|---|---|---|---|---|
| high views, near-zero purchases | 215 | 2,421,874 | 88.1 | 7,791 |
| unflagged | 207 | 326,372 | 11.9 | 7,567 |
| purchases with no views | 8 | 0 | 0.0 | 645 |

Half the catalog (215 of 430 products) holds 88.1% of all viewing and turns views into purchases at **0.32%**. The unflagged half converts at **2.32%** — about seven times higher.

### Query 1 — top 20 products by views (every one is flagged)

| Product | Views | Add to carts | Purchases | View→purchase % |
|---|---|---|---|---|
| Google Navy Speckled Tee | 56,466 | 14,094 | 157 | 0.28 |
| Super G Unisex Joggers | 52,758 | 12,015 | 285 | 0.54 |
| Google Zip Hoodie F/C | 49,795 | 13,011 | 256 | 0.51 |
| Google Campus Bike Eco Tee Navy | 43,140 | 11,631 | 48 | 0.11 |
| Google Women's Striped L/S | 42,142 | 11,847 | 0 | 0.0 |
| Android Large Removable Sticker Sheet | 38,604 | 10,395 | 55 | 0.14 |
| Android SM S/F18 Sticker Sheet | 37,988 | 10,347 | 115 | 0.30 |
| Google Tee Yellow | 34,873 | 9,090 | 36 | 0.10 |
| Google F/C Long Sleeve Tee Charcoal | 34,275 | 9,551 | 0 | 0.0 |
| Google Badge Heavyweight Pullover Black | 33,602 | 10,139 | 184 | 0.55 |
| YouTube Icon Tee Grey | 33,523 | 5,631 | 66 | 0.20 |
| Google Small Standard Journal Navy | 33,492 | 9,387 | 75 | 0.22 |
| Google Heather Green Speckled Tee | 33,034 | 6,033 | 76 | 0.23 |
| Android Super Hero 3D Framed Art | 32,278 | 8,000 | 31 | 0.10 |
| Google Crewneck Sweatshirt Navy | 32,271 | 10,631 | 225 | 0.70 |
| Android Large Trace Journal Black | 32,257 | 8,565 | 25 | 0.08 |
| Google Sherpa Zip Hoodie Charcoal | 32,219 | 5,837 | 105 | 0.33 |
| Google Tee Green | 31,578 | 8,136 | 18 | 0.06 |
| Google Land & Sea French Terry Sweatshirt | 31,068 | 5,180 | 30 | 0.10 |
| Android Techie 3D Framed Art | 31,021 | 8,134 | 40 | 0.13 |

The full flagged list (Report 1) runs to 223 products. Inside it: **18 flagged products record exactly zero purchases** across 192,516 views between them, and one product — **Google Tracking Hat, 2,893 views — records zero add_to_carts as well**: nobody even starts to buy it.

The other two top-20 lists (Reports 3.1 and 3.2) add two cautions. Top by purchases is led by **`(not set)` — 448 purchase appearances against 9 views and 144 carts** — an unnamed-item tracking gap, ahead of the best real product (Super G Unisex Joggers, 285). Top by view-to-purchase *rate* is all tiny-volume items: Gift Card $100 at 66.67% on 18 views, Gift Card $25 at 51.22% on 82 views, then campus mugs, pins and keychains. The highest rates in the store belong to products almost nobody sees.

### Query 2 — the view → cart spread (290 products with ≥ 500 viewers)

| Products in set | Min % | Q1 % | Median % | Q3 % | Max % |
|---|---|---|---|---|---|
| 290 | 0.0 | 19.76 | 24.51 | 28.99 | 42.6 |

The middle half of all products sits inside a band about 9 points wide (19.76%–28.99%). The leak is not a few bad products — nearly every product loses roughly three of four viewers at the same step, by roughly the same amount.

### Query 2 — top 20 products by viewers

| Product | Viewers | Adders after view | View→cart % |
|---|---|---|---|
| Super G Unisex Joggers | 14,713 | 3,407 | 23.16 |
| Google Zip Hoodie F/C | 13,869 | 3,492 | 25.18 |
| Google Navy Speckled Tee | 13,696 | 3,444 | 25.15 |
| YouTube Icon Tee Grey | 12,696 | 2,094 | 16.49 |
| Google Campus Bike Eco Tee Navy | 11,339 | 3,023 | 26.66 |
| Google Land & Sea Cotton Cap | 10,796 | 3,540 | 32.79 |
| YouTube Icon Tee Charcoal | 10,700 | 1,975 | 18.46 |
| YouTube Leather Strap Hat Black | 10,543 | 3,181 | 30.17 |
| Google Land & Sea French Terry Sweatshirt | 10,201 | 1,862 | 18.25 |
| Android SM S/F18 Sticker Sheet | 10,007 | 2,833 | 28.31 |
| Android Large Removable Sticker Sheet | 9,918 | 2,794 | 28.17 |
| Google F/C Long Sleeve Tee Charcoal | 9,640 | 2,517 | 26.11 |
| Google Women's Striped L/S | 9,541 | 2,974 | 31.17 |
| YouTube Twill Sandwich Cap Black | 9,519 | 2,694 | 28.30 |
| Google Sherpa Zip Hoodie Charcoal | 9,415 | 1,972 | 20.95 |
| Google Speckled Beanie Navy | 9,314 | 3,048 | 32.72 |
| Google Badge Heavyweight Pullover Black | 9,080 | 2,564 | 28.24 |
| Google Heather Green Speckled Tee | 9,052 | 1,811 | 20.01 |
| Google Crewneck Sweatshirt Navy | 8,754 | 2,762 | 31.55 |
| Google Heathered Pom Beanie | 8,661 | 2,938 | 33.92 |

Read against Query 1, this is the phase's central contrast: the biggest flagged products cart **normally** — Super G Joggers 23.16%, Navy Speckled Tee 25.15%, Zip Hoodie F/C 25.18%, all inside the healthy band — yet end at 0.28–0.54% view-to-purchase. Their viewers put things in carts at the usual rate; the purchases then barely appear.

### Query 3, Step 0 — revenue coverage (the trust check)

| Month | Purchase events | Events with value | % with value | Total revenue |
|---|---|---|---|---|
| 202011 | 2,054 | 1,998 | 97.3 | 144,283.60 |
| 202012 | 2,434 | 2,340 | 96.1 | 160,559.55 |
| 202101 | 1,204 | 904 | 75.1 | 57,360.51 |

November and December revenue is nearly complete. January is not: 300 of its 1,204 purchase events (24.9%) carry no `value` at all, so every January revenue-side number below is a lower bound.

### Query 3, Step 1 — monthly factors

| Month | Users | Buyers | Buyer share % | Orders | Revenue | Revenue per buyer | Avg order value |
|---|---|---|---|---|---|---|---|
| 202011 | 79,421 | 1,532 | 1.93 | 2,054 | 144,283.60 | 94.18 | 70.25 |
| 202012 | 104,315 | 1,975 | 1.89 | 2,434 | 160,559.55 | 81.30 | 65.97 |
| 202101 | 94,790 | 1,069 | 1.13 | 1,204 | 57,360.51 | 53.66 | 47.64 |

### Query 3, Step 2 — month-over-month change % (November = baseline)

| Month | Users | Buyers | Buyer share | Orders | Revenue | Revenue per buyer | Avg order value |
|---|---|---|---|---|---|---|---|
| 202012 | +31.34 | +28.92 | −2.07 | +18.50 | +11.28 | −13.68 | −6.09 |
| 202101 | −9.13 | −45.87 | −40.21 | −50.53 | −64.27 | −34.00 | −27.79 |

## Findings

1. **The gap is concentrated at the top of the catalog.** 215 flagged products hold 88.1% of all views and convert them at 0.32%, against 2.32% for the unflagged half. The store's problem is not a long tail of weak products — it is that its most-viewed products are its worst converters.

2. **The view → cart leak is site-wide, not product-specific.** The middle half of products clusters in a ~9-point band (19.76%–28.99%, median 24.51%). A leak this uniform points at the product-page / cart experience itself — the same conclusion Phases 3 and 4 reached from the funnel and the segments. Real outliers exist at both ends: a 0% floor (the broken-listing pattern, e.g. Google Tracking Hat's zero carts) and a 42.6% ceiling.

3. **The biggest products fail *after* the cart — a second, separate leak.** The top flagged products add to cart at healthy rates (23–25%) but record almost no purchases. Query 1 and Query 2 together split Phase 3's leak in two: a site-wide view → cart friction that hits everyone, and a cart → recorded-purchase failure concentrated in the biggest products — where the data problems below live.

4. **Some "zero purchases" are a naming artifact — but the low conversion is real.** The 8 "purchases with no views" products are purchase-side spellings of viewed products: `Womens Google Striped LS` (89 purchases) vs `Google Women's Striped L/S` (42,142 views, 0 purchases); `Google F/C Longsleeve Charcoal` (164) vs `Google F/C Long Sleeve Tee Charcoal` (34,275 views, 0); `Google Unisex Eco Tee Black` (156) vs `Google Eco Tee Black` (20,989 views, 0). Merging the clear pairs moves each product only to 0.21–0.74% — the exact zeros are an artifact, the near-zero conversion is not.

5. **December's revenue growth was traffic alone.** Users +31.34% (and +27.1% per day, so not the extra day), buyer share essentially flat (1.93% → 1.89%), revenue per buyer −13.68% — itself split between smaller orders (AOV −6.09%) and fewer orders per buyer (1.34 → 1.23). Revenue rose +11.28% because far more people came, each worth less: the revenue view of Phase 5's finding that December's growth was first-time buyers.

6. **January fell on every factor — with one measurement warning.** Users −9.13%, buyer share −40.21%, revenue per buyer −34.00%, revenue −64.27%. The traffic and share drops are exact; the revenue drops are overstated, because 24.9% of January's purchase events carry no value (Step 0). January was clearly much worse — by less than the printed −64.27%.

## Verification

- Query 1's categories reconcile exactly: 215 + 207 + 8 = 430 products; 2,421,874 + 326,372 + 0 = 2,748,246 views; 7,791 + 7,567 + 645 = 16,003 purchase appearances. Report 1's rows sum to the category totals (flagged: 2,421,874 views, 582,847 carts, 7,791 purchases; no-view: 645 purchases).
- Step 1 reconciles with Phase 5 to the unit. December users 104,315 = 99,664 first-seen + 4,651 November-cohort returners; January users 94,790 = 91,069 implied first-seen + 1,204 + 2,517 cohort returners. December buyers 1,975 = 1,877 first-time + 98 November-cohort repeats; January buyers 1,069 = 1,010 implied first-time + 14 + 45 repeats.
- Step 1's orders equal Step 0's purchase events (2,054 / 2,434 / 1,204) and its revenue equals Step 0's totals.
- The decomposition identity closes on unrounded values: for December, 1.3134 (users) × 0.9815 (buyer share) × 0.8633 (revenue per buyer) = 1.1128 = the revenue ratio. One display note: Step 2's buyer-share change (−2.07%) is computed from Step 1's stored, 2-decimal share; from unrounded shares it is −1.85%. All other Step 2 columns are stored exactly, so this is the only cell where display rounding shows.
- Revenue source was validated before use: on purchase events carrying both measures, item revenue (price × quantity summed) matches the recorded `value` within ±0.25% in every month. Two other candidate fields were audited and rejected: `event_value_in_usd` covers exactly the same events at whole-dollar rounding, and `user_ltv.revenue` is lifetime-grain and would double-count repeat buyers.

## Limitations

- **`item_name` is the stable key, not a perfect one.** Purchase-side spelling variants split some products' purchases away from their views and carts, so product-level purchase counts for the affected products are understated and a handful of products appear twice (once per spelling). Merging the clear pairs leaves every merged product at or below ~1% view-to-purchase, so the findings stand — but exact per-product purchase counts for the affected names should be read as lower bounds.
- **450 purchase events are bare** — no `value`, no items, no `transaction_id` (the same 450 events Phase 2 counted as missing transaction IDs). Their revenue is unrecoverable from any field in the dataset. January carries 300 of them (24.9% of its purchase events), so January revenue, revenue per buyer and average order value are lower bounds, and their month-over-month drops in Step 2 are overstated. Traffic and buyer-share numbers are unaffected.
- **Query 2's level is not comparable to Phase 3's.** The 24.51% median and Phase 3's 17.64% measure the same funnel step over the same 30-day length, but with a different anchor (first product view vs first page_view) and a different unit (per product vs per user, counted once). Compare the spread's *shape* — tight and uniform — not its level.
- **`(not set)` is inside the totals.** 448 purchase appearances carry no item name at all (with 144 carts and 9 views). They are excluded from every named-product table but included in store-level totals.
- All counts use GA4's device-level `user_pseudo_id`, so "users" and "buyers" are devices, not identified people — the same caveat as every phase.

## SQL

### Query 1 — `06_product_gaps.sql`

```sql
-- Query 1: Product view-to-purchase gap (from 2020-11-01 to 2021-01-31)
CREATE TEMP TABLE product_gap AS (
  WITH item_events AS (
    SELECT 
      event_name,
      item.item_id AS item_id,
      item.item_name AS item_name
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
      UNNEST(items) AS item 
    WHERE event_name IN ('view_item','add_to_cart','purchase') 
  )

  SELECT 
    item_name,
    COUNT(DISTINCT item_id) AS item_ids_seen,
    COUNTIF(event_name = 'view_item') AS views,
    COUNTIF(event_name = 'add_to_cart') AS add_to_carts,
    COUNTIF(event_name = 'purchase') AS purchases,
    ROUND(100.0 * COUNTIF(event_name = 'purchase') / NULLIF(COUNTIF(event_name = 'view_item'),0),2) AS view_to_purchase_pct,
    CASE 
      WHEN COUNTIF(event_name = 'view_item') >= 500 
        AND COUNTIF(event_name = 'purchase')*1.0 / NULLIF(COUNTIF(event_name = 'view_item'),0) <= 0.01
        THEN 'high views, near-zero purchases'
      WHEN COUNTIF(event_name = 'view_item') = 0
        AND COUNTIF(event_name = 'purchase') > 0
        THEN 'purchases with no views'
      ELSE ''
    END AS flag
  FROM item_events
  GROUP BY item_name);

  -- Report 1: The flagged products
  SELECT *
  FROM product_gap
  WHERE flag != ''
  ORDER BY views DESC;

  -- Report 2: Category summary (how many products fall in each group)
  -- and how much of the store's total viewing they account for
  SELECT 
    CASE WHEN flag='' THEN 'unflagged' ELSE flag END AS category,
    COUNT(*) AS products,
    SUM(views) AS total_views,
    ROUND(100.0 * SUM(views) / SUM(SUM(views)) OVER (),1) AS pct_of_all_views,
    SUM(purchases) AS total_purchases
  FROM product_gap 
  GROUP BY category
  ORDER BY total_views DESC;

-- Report 3: the headline products (top 20 by views, flagged or not)
SELECT *
FROM product_gap
ORDER BY views DESC, purchases DESC
LIMIT 20;

-- Report 3.1: top 20 products by purchases 
SELECT *
FROM product_gap
ORDER BY purchases DESC
LIMIT 20;

-- Report 3.2: top 20 products by view_to_purchase_pct
SELECT *
FROM product_gap
ORDER BY view_to_purchase_pct DESC
LIMIT 20;
```

### Query 2 — `06_product_view_to_cart.sql`

```sql
-- Query 2: Is the view_item -> add_to_cart leak product-specific or site-wide?
CREATE TEMP TABLE product_step AS (
  WITH product_users AS (
    SELECT 
      user_pseudo_id,
      item.item_name AS item_name,
      MIN(CASE WHEN event_name = 'view_item' THEN event_timestamp END) AS first_view_ts,
      MIN(CASE WHEN event_name = 'add_to_cart' THEN event_timestamp END) AS first_cart_ts 
    FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`,
      UNNEST(items) AS item
    WHERE event_name IN ('view_item', 'add_to_cart') 
    GROUP BY user_pseudo_id,item_name
  )

SELECT
  item_name,
  COUNTIF(first_view_ts IS NOT NULL) AS viewers,
  COUNTIF(
    first_cart_ts IS NOT NULL
    AND first_cart_ts >= first_view_ts 
    AND TIMESTAMP_DIFF(TIMESTAMP_MICROS(first_cart_ts), TIMESTAMP_MICROS(first_view_ts), DAY) <= 30) AS adders_after_view
FROM product_users 
GROUP BY item_name);

-- Top 20 products by viewers
SELECT *,
  ROUND(100.0*adders_after_view/NULLIF(viewers,0),2) AS view_to_cart_pct
FROM product_step
ORDER BY viewers DESC
LIMIT 20;

-- Summary: the spread across all the products with >= 500 viewers (min/Q1/Q3/max)
WITH spread_set AS (
  SELECT
    ROUND(100.0*adders_after_view/NULLIF(viewers,0),2) AS view_to_cart_pct
  FROM product_step
  WHERE viewers >= 500
)

SELECT 
  COUNT(*) AS products_in_set,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(0)] AS min_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(1)] AS q1_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(2)] AS median_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(3)] AS q3_pct,
  APPROX_QUANTILES(view_to_cart_pct,4)[OFFSET(4)] AS max_pct,
FROM spread_set;
```

### Query 3 — `06_revenue_decomposition.sql`

```sql
-- Query 3: Monthly revenue decomposition (Nov 2020 - Jan 2021)
-- Step 0: revenue coverage check, per month 
WITH purchase_rev AS (
  SELECT
    SUBSTR(event_date, 1, 6) AS month,
    (SELECT 
      COALESCE(CAST(ep.value.int_value AS FLOAT64), ep.value.double_value,ep.value.float_value)
    FROM UNNEST(event_params) AS ep 
    WHERE ep.key = 'value') AS revenue
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'purchase' AND event_date BETWEEN '20201101' AND '20210131'
)

SELECT 
  month,
  COUNT(*) AS purchase_events,
  COUNTIF(revenue IS NOT NULL) AS events_with_value,
  ROUND(100.0*COUNTIF(revenue IS NOT NULL)/COUNT(*), 1) AS pct_with_value,
  ROUND(SUM(revenue),2) AS total_revenue 
FROM purchase_rev
GROUP BY month
ORDER BY month;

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

SELECT *
FROM monthly_factors
ORDER BY month;

-- Step 2: month-over-month change
SELECT 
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
```

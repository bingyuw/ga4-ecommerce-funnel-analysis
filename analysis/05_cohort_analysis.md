# Phase 5 — Cohort Retention Analysis

**Question:** Do users come back after their first month — and do they buy when they do?

**Data:** GA4 obfuscated sample ecommerce (`bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`), 2020-11-01 to 2021-01-31, 270,154 users. Queries: `05_cohort_retention.sql` (Query 1), `05_purchase_cohort_retention.sql` (Query 2).

## Design

Two cohort tables, same triangle shape. Rows are cohorts; columns are months **since** the cohort started (Month 1, Month 2) — not calendar months.

- **Query 1 — engagement cohorts.** A user joins the cohort of the month they were **first seen** (any event). Retention = engaged again (any event) in a later month. Buyer counts are layered on top: of each month's returners, how many bought that month.
- **Query 2 — purchase cohorts.** A user joins the cohort of the month of their **first purchase**. Retention = **bought again only** (no engagement measure). This sizes the repeat-buyer population that Phase 6's revenue analysis builds on.

Rules that apply to both:

- **Fixed base, independent months.** Every percentage divides by the original cohort size. A user who skips December and returns in January still counts as January-retained — months are not a chain.
- **January 2021 cohort excluded.** The data ends Jan 31, so a January cohort has no observable following month (right-censoring). For the same reason, the December cohort has no Month 2 (NULL, by design).
- **Users, not events.** Every flag is per user ("at least one"), so a user with 200 events in a month counts once — the count-users-not-events discipline from Phases 2–3.
- **Seasonality caveat (read before comparing cohorts).** The two Month 1 cells are different calendar months: November's Month 1 is December (holiday peak), December's Month 1 is January (post-holiday). A November-vs-December gap mixes a cohort difference with a season difference.

## Results

### Query 1 — engagement retention

| Cohort | Cohort users | Month 1 returned | Month 1 retention | Month 2 returned | Month 2 retention |
|---|---|---|---|---|---|
| 2020-11 | 79,421 | 4,651 (Dec) | 5.86% | 1,204 (Jan) | 1.52% |
| 2020-12 | 99,664 | 2,517 (Jan) | 2.53% | — | — |

### Query 1 — buyers among the returners

| Cohort | Month 1 buyers | % of Month 1 returners | % of cohort | Month 2 buyers | % of Month 2 returners | % of cohort |
|---|---|---|---|---|---|---|
| 2020-11 | 457 | 9.83% | 0.58% | 95 | 7.89% | 0.12% |
| 2020-12 | 153 | 6.08% | 0.15% | — | — | — |

### Query 2 — purchase cohorts (repeat purchase only)

| Buyer cohort | Cohort users | Month 1 repeat buyers | % of cohort | Month 2 repeat buyers | % of cohort |
|---|---|---|---|---|---|
| 2020-11 | 1,532 | 98 (Dec) | 6.40% | 14 (Jan) | 0.91% |
| 2020-12 | 1,877 | 45 (Jan) | 2.40% | — | — |

## Findings

1. **Retention is low and decays fast.** Of November's 79,421 first-time users, 5.86% engaged again in December and only 1.52% were active in January. About 19 of every 20 new users did not come back in the month after they arrived.
2. **The users who do return are the buyers.** In December, 9.83% of November's returners bought something — but they were only 4,651 people, so buyers were just 0.58% of the full cohort. The store's problem is not converting returners; it is that almost nobody returns.
3. **January is weak in every table.** December's cohort retained into January at 2.53% vs November's 5.86% into December; repeat purchase fell the same way (2.40% vs 6.40%). Both Month 1 columns point the same direction, consistent with a post-holiday drop — the seasonality caveat means this cannot be credited to the cohorts themselves.
4. **December produced the most first-time buyers** — 1,877, ahead of November's 1,532 (the remaining 1,010 of the 4,419 total buyers first bought in January). The holiday month was an acquisition month, not a loyalty month.
5. **Repeat buying is rare.** Only 6.40% of November's buyers bought again in December, and 0.91% in January. Of the 457 November-cohort users who bought in December, just 98 had already bought in November — the other 359 were first-time buyers. Most buyers buy once, which is the population Phase 6's revenue decomposition has to explain.

## Verification

- Retention chain holds in every cell: buyers ≤ returners ≤ cohort.
- Engagement cohorts plus the excluded January cohort reconcile to all 270,154 users (79,421 + 99,664 + 91,069); buyer cohorts reconcile to all 4,419 buyers (1,532 + 1,877 + 1,010 derived for January).
- Query 2's cohorts sit inside Query 1's as designed: the 98 repeat buyers are a subset of the 457 December buyers in Query 1's November row.
- An early run produced impossible 100% retention cells; the cause was a one-digit typo in a January date bound (2020 instead of 2021) in a hand-copied query. Fixed, re-run top to bottom, and the corrected results are the ones reported here.

## Limitations

- **Three months only.** The December cohort can be followed for one month, the January cohort not at all. Nothing here measures retention beyond two months.
- **Seasonality is confounded with cohort age** (see caveat above); separating the two would need the same calendar month observed for two different cohorts, which this dataset cannot provide for Month 1.
- **No channel break.** The brief's optional entry-channel slice was skipped by decision: 42.2% of entrants are Unattributed (excluded by the Phase 2 rule), and the remaining buyer cells are already small (95 users at the smallest) — a channel split would report percentages on a few dozen users.
- **Identity is device-level.** `user_pseudo_id` identifies a browser/device, not a person; the same person on two devices appears as two users, which can only understate true retention.

## SQL

The exact queries as run, copied verbatim from the run files.

### Query 1 — 05_cohort_retention.sql

```sql
 -- Query 1: Engagement Cohort Retention
 -- Create a TEMP table that can be used across queries
CREATE TEMP TABLE user_activity AS (
 SELECT
    user_pseudo_id,
    CASE 
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2020-12-01') THEN '2020-11'
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2021-01-01') THEN '2020-12'
      ELSE '2021-01'
    END AS cohort_month,
    
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-01-01'),1,0)) AS engaged_dec,
    MAX(IF(event_name = 'purchase' AND event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-01-01'),1,0)) AS bought_dec,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-02-01'),1,0)) AS engaged_jan,
    MAX(IF(event_name = 'purchase' AND event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-02-01'),1,0)) AS bought_jan

  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  GROUP BY user_pseudo_id
);

-- Section 1: engagement retention only
  -- November cohort's Month 1 = December, Month 2 = January; 
  -- December cohort's Month 1 = January, Month 2 does not exist (NULL).
WITH cohort_retention AS (
  SELECT 
    cohort_month,
    COUNT(*) AS cohort_users,
    COUNTIF(IF(cohort_month = '2020-11',engaged_dec,engaged_jan) = 1) AS m1_returned,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(engaged_jan = 1) END AS m2_returned
  FROM user_activity 
  WHERE cohort_month IN ('2020-11', '2020-12')
  GROUP BY cohort_month
)
SELECT
  cohort_month,
  cohort_users,
  m1_returned,
  ROUND(m1_returned*100.0/cohort_users,2) AS month1_retention_pct,
  m2_returned,
  ROUND(m2_returned*100.0/cohort_users,2) AS month2_retention_pct
FROM cohort_retention
ORDER BY cohort_month;

-- Section 2: purchase percentage (of returned users of the month and of total users of the month)
WITH cohort_purchases AS (
  SELECT 
    cohort_month,
    COUNT(*) AS cohort_users,
    COUNTIF(IF(cohort_month='2020-11',engaged_dec,engaged_jan)=1) AS m1_returned,
    COUNTIF(IF(cohort_month='2020-11',bought_dec,bought_jan)=1) AS m1_buyers,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(engaged_jan=1) END AS m2_returned,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(bought_jan=1) END AS m2_buyers
  FROM user_activity
  WHERE cohort_month IN ('2020-11','2020-12')
  GROUP BY cohort_month
)
SELECT cohort_month,cohort_users,
  m1_returned,m1_buyers,
  ROUND(m1_buyers*100.0/NULLIF(m1_returned,0),2)AS month1_buyers_pct_of_returners,
  ROUND(m1_buyers*100.0/cohort_users,2)AS month1_buyers_pct_of_cohort,
  m2_returned,m2_buyers,
  ROUND(m2_buyers*100.0/NULLIF(m2_returned,0),2)AS month2_buyers_pct_of_returners,
  ROUND(m2_buyers*100.0/cohort_users,2)AS month2_buyers_pct_of_cohort,
FROM cohort_purchases
ORDER BY cohort_month;




```

### Query 2 — 05_purchase_cohort_retention.sql

```sql
-- Query 2: Purchase cohort retention
CREATE TEMP TABLE buyer_activity AS (
  SELECT user_pseudo_id,
    CASE 
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2020-12-01') THEN '2020-11'
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2021-01-01') THEN '2020-12'
      ELSE '2021-01' END AS buyer_cohort_month,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-01-01'),1,0)) AS bought_dec,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01') AND event_timestamp < UNIX_MICROS(TIMESTAMP '2021-02-01'),1,0)) AS bought_jan
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'purchase'
  GROUP BY user_pseudo_id
  ORDER BY buyer_cohort_month
);

WITH buyer_counts AS (
  SELECT 
    buyer_cohort_month,
    COUNT(*) AS buyer_cohort_users,
    COUNTIF(IF(buyer_cohort_month = '2020-11',bought_dec, bought_jan)=1) AS m1_repeated_buyers,
    CASE WHEN (buyer_cohort_month = '2020-11') THEN COUNTIF(bought_jan=1) END AS m2_repeated_buyers
  FROM buyer_activity
  WHERE buyer_cohort_month IN ('2020-11','2020-12')
  GROUP BY buyer_cohort_month
)

SELECT 
  buyer_cohort_month,
  buyer_cohort_users,
  m1_repeated_buyers,
  ROUND(m1_repeated_buyers * 100.0/NULLIF(buyer_cohort_users,0),2) AS month1_repeat_buyers_pct_of_cohort,
  m2_repeated_buyers,
  ROUND(m2_repeated_buyers * 100.0/NULLIF(buyer_cohort_users,0),2) AS month2_repeat_buyers_pct_of_cohort
FROM buyer_counts 
ORDER BY buyer_cohort_month;

```

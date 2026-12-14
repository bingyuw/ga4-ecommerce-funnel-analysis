-- ============================================================
-- Phase 5, Query 1: Engagement Cohort Retention
-- (Sibling file: 05_purchase_cohort_retention.sql = Query 2)
-- Question: of the users who first engaged in a month, how
-- many engaged again 1 and 2 months later — and of those,
-- how many actually purchased?
--
-- Design (agreed Oct 22): rows are cohorts (start month);
-- columns are months SINCE the cohort started (Month 1,
-- Month 2) — not calendar months. November's Month 1 is
-- December; December's Month 1 is January. November is the
-- headline (per the brief); December is the comparison row.
-- The January 2021 cohort is excluded: its Month 1 would be
-- February and the data ends 2021-01-31 (right-censoring).
-- December's Month 2 does not exist either — those cells
-- come out NULL, the triangle's empty corner.
--
-- STRUCTURE: the per-user base table is built ONCE, at the
-- top, as a TEMP table (single source of truth for the
-- cohort rule and the flags). The two sections below are
-- separate output tables — his design (Oct 22) — computed
-- from that one shared base:
--   Section 1: engagement retention ONLY.
--   Section 2: purchase numbers ONLY (for the same cohorts).
-- If a combined comparison table is wanted later, the two
-- outputs join on cohort_month.
-- RUN NOTE: TEMP tables live only inside one run of the
-- script, so run this file TOP TO BOTTOM. A section cannot
-- run alone in a fresh run — re-run the base block with it.
--
-- Definitions: base = users whose FIRST event in the data
-- falls in the cohort month. (For November, "engaged in
-- November" and "first seen in November" are the same
-- people — the dataset starts 2020-11-01.) "Returned" in a
-- month = at least one event of ANY type. "Bought" = at
-- least one purchase event; bought is a subset of returned
-- by construction. Each following month is measured
-- INDEPENDENTLY against the fixed cohort base (a user who
-- skips December but engages in January still counts in
-- January). Purchase share uses both denominators: buyers
-- as a share of that month's returners (headline) and as a
-- share of the whole cohort.
--
-- Caveat: the two Month-1 cells are different CALENDAR
-- months (December = holiday peak, January = post-holiday),
-- so a Nov-vs-Dec cohort gap mixes a cohort effect with a
-- season effect.
--
-- Time convention: event_timestamp is INT64 microseconds
-- since epoch (UTC), as in Phases 3–4. Month boundaries are
-- written IN THE CODE as UNIX_MICROS(TIMESTAMP 'YYYY-MM-DD')
-- — midnight UTC on the 1st of the month — so every reader
-- can see which date each boundary is, with no unexplained
-- constants. Months used: Nov 2020, Dec 2020, Jan 2021,
-- and the closing boundary Feb 1, 2021.
-- Checks: per row, buyers <= returners <= cohort users;
-- each cohort <= 270,154 (Phase 1 total users).
-- ============================================================


-- ============================================================
-- SHARED BASE (run first): one row per user — their cohort
-- (month of FIRST event) plus engaged/bought flags for each
-- calendar month. Both sections read THIS table.
-- ============================================================

CREATE TEMP TABLE user_activity AS (
  SELECT
    user_pseudo_id,
    CASE
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2020-12-01') THEN '2020-11'
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2021-01-01') THEN '2020-12'
      ELSE '2021-01'
    END AS cohort_month,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-01-01'), 1, 0)) AS engaged_dec,
    MAX(IF(event_name = 'purchase'
           AND event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-01-01'), 1, 0)) AS bought_dec,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-02-01'), 1, 0)) AS engaged_jan,
    MAX(IF(event_name = 'purchase'
           AND event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-02-01'), 1, 0)) AS bought_jan
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  GROUP BY user_pseudo_id
);


-- ============================================================
-- SECTION 1: Engagement retention ONLY
-- (returned = any event; no purchase numbers in this table)
-- ============================================================

WITH cohort_retention AS (
  -- Map calendar months to cohort AGE: November cohort's
  -- Month 1 = December, Month 2 = January; December cohort's
  -- Month 1 = January, Month 2 does not exist (NULL).
  SELECT
    cohort_month,
    COUNT(*) AS cohort_users,
    COUNTIF(IF(cohort_month = '2020-11', engaged_dec, engaged_jan) = 1) AS m1_returned,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(engaged_jan = 1) END AS m2_returned
  FROM user_activity
  WHERE cohort_month IN ('2020-11', '2020-12')
  GROUP BY cohort_month
)
SELECT
  cohort_month,
  cohort_users,
  m1_returned,
  ROUND(m1_returned * 100.0 / cohort_users, 2) AS month1_retention_pct,
  m2_returned,
  ROUND(m2_returned * 100.0 / cohort_users, 2) AS month2_retention_pct
FROM cohort_retention
ORDER BY cohort_month;


-- ============================================================
-- SECTION 2: Purchase numbers ONLY (same engagement cohorts)
-- (buyers per cohort age-month, with both denominators; the
-- returner counts are computed inside as denominators and
-- are the same numbers Section 1 reports)
-- ============================================================

WITH cohort_purchases AS (
  SELECT
    cohort_month,
    COUNT(*) AS cohort_users,
    COUNTIF(IF(cohort_month = '2020-11', engaged_dec, engaged_jan) = 1) AS m1_returned,
    COUNTIF(IF(cohort_month = '2020-11', bought_dec, bought_jan) = 1) AS m1_buyers,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(engaged_jan = 1) END AS m2_returned,
    CASE WHEN cohort_month = '2020-11' THEN COUNTIF(bought_jan = 1) END AS m2_buyers
  FROM user_activity
  WHERE cohort_month IN ('2020-11', '2020-12')
  GROUP BY cohort_month
)
SELECT
  cohort_month,
  m1_buyers,
  ROUND(m1_buyers * 100.0 / NULLIF(m1_returned, 0), 2) AS month1_buyers_pct_of_returners,
  ROUND(m1_buyers * 100.0 / cohort_users, 2) AS month1_buyers_pct_of_cohort,
  m2_buyers,
  ROUND(m2_buyers * 100.0 / NULLIF(m2_returned, 0), 2) AS month2_buyers_pct_of_returners,
  ROUND(m2_buyers * 100.0 / cohort_users, 2) AS month2_buyers_pct_of_cohort
FROM cohort_purchases
ORDER BY cohort_month;

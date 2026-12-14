-- ============================================================
-- Phase 5, Query 2: Purchase Cohort Retention
-- (Sibling file: 05_cohort_retention.sql = Query 1)
-- Question: of the users who first BOUGHT in a month, how
-- many bought again 1 and 2 months later?
--
-- Design (agreed Oct 22): this cohort studies purchase
-- behavior ONLY. Base = users whose FIRST purchase falls in
-- the cohort month. (November row: identical to "purchased
-- in November", since the data starts 2020-11-01. December
-- row: first purchase in December — these users may have
-- ENGAGED in November without buying, so this file's
-- December cohort is NOT a subset of Query 1's December
-- cohort.) Retention = bought again in that month; there
-- are deliberately NO engagement numbers for this group.
-- Reason: Phase 6 studies revenue, and this table sizes the
-- repeat-buyer population whose spending Phase 6 analyzes.
--
-- STRUCTURE: the per-buyer base table is built ONCE, at the
-- top, as ONE TEMP table (single source of truth for the
-- first-purchase rule and the flags). It was originally two
-- TEMP tables (cohort assignment, then a re-join to attach
-- the flags); merged into one on Oct 25, because both steps
-- aggregate the same rows — purchase events grouped by
-- user — so one scan computes the MIN and the flags
-- together and the join added nothing.
-- OUTPUT: ONE combined table — cohort sizes, repeat-buyer
-- counts and percentages side by side, for easy comparison
-- (his call, Oct 25; this replaces the Oct 22 plan of
-- separate size-only and repeat-only output tables — the
-- counts Section 1 used to report now live in this table's
-- buyer_cohort_users column).
-- RUN NOTE: TEMP tables live only inside one run of the
-- script, so run this file TOP TO BOTTOM. The output query
-- cannot run alone in a fresh run — re-run the base block
-- with it.
--
-- Triangle rules (same as Query 1): columns are months
-- SINCE the cohort's first purchase. November's Month 1 is
-- December, Month 2 is January; December's Month 1 is
-- January and its Month 2 does not exist (NULL). The
-- January 2021 buyer cohort is excluded — no following
-- month is observable (right-censoring). Months are
-- measured independently against the fixed base: a buyer
-- who skips December but buys in January counts in January.
--
-- Time convention: event_timestamp is INT64 microseconds
-- since epoch (UTC), as in Phases 3–4. Month boundaries are
-- written IN THE CODE as UNIX_MICROS(TIMESTAMP 'YYYY-MM-DD')
-- — midnight UTC on the 1st of the month — so every reader
-- can see which date each boundary is, with no unexplained
-- constants. Months used: Nov 2020, Dec 2020, Jan 2021,
-- and the closing boundary Feb 1, 2021.
-- Checks: repeat buyers per month <= that row's buyer
-- cohort; this file's November cohort <= Query 1's November
-- cohort (every November buyer also engaged in November).
-- ============================================================


-- ============================================================
-- SHARED BASE (run first): one row per buyer — the month of
-- their FIRST purchase (from the MIN) and the bought-again
-- flags for each calendar month, all from ONE scan of the
-- purchase events.
-- ============================================================

CREATE TEMP TABLE buyer_activity AS (
  SELECT
    user_pseudo_id,
    CASE
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2020-12-01') THEN '2020-11'
      WHEN MIN(event_timestamp) < UNIX_MICROS(TIMESTAMP '2021-01-01') THEN '2020-12'
      ELSE '2021-01'
    END AS buyer_cohort_month,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2020-12-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-01-01'), 1, 0)) AS bought_dec,
    MAX(IF(event_timestamp >= UNIX_MICROS(TIMESTAMP '2021-01-01')
           AND event_timestamp <  UNIX_MICROS(TIMESTAMP '2021-02-01'), 1, 0)) AS bought_jan
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'purchase'
  GROUP BY user_pseudo_id
);


-- ============================================================
-- OUTPUT: buyer cohorts and repeat purchase in ONE table —
-- cohort size, Month 1 and Month 2 repeat-buyer counts,
-- each with its percentage of the cohort.
-- ============================================================

WITH buyer_counts AS (
  -- Map calendar months to cohort AGE: November cohort's
  -- Month 1 = December, Month 2 = January; December
  -- cohort's Month 1 = January, Month 2 does not exist.
  SELECT
    buyer_cohort_month,
    COUNT(*) AS buyer_cohort_users,
    COUNTIF(IF(buyer_cohort_month = '2020-11', bought_dec, bought_jan) = 1) AS m1_repeat_buyers,
    CASE WHEN buyer_cohort_month = '2020-11' THEN COUNTIF(bought_jan = 1) END AS m2_repeat_buyers
  FROM buyer_activity
  WHERE buyer_cohort_month IN ('2020-11', '2020-12')
  GROUP BY buyer_cohort_month
)
SELECT
  buyer_cohort_month,
  buyer_cohort_users,
  m1_repeat_buyers,
  ROUND(m1_repeat_buyers * 100.0 / buyer_cohort_users, 2) AS month1_repeat_buyers_pct_of_cohort,
  m2_repeat_buyers,
  ROUND(m2_repeat_buyers * 100.0 / buyer_cohort_users, 2) AS month2_repeat_buyers_pct_of_cohort
FROM buyer_counts
ORDER BY buyer_cohort_month;

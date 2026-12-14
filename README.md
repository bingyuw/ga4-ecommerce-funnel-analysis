# GA4 E-Commerce Funnel Analysis — Where Did the Buyers Go?

## Overview

269,792 people visited the Google Merchandise Store in this dataset. Only 0.82% bought something. This project uses 4.3 million GA4 events (Nov 2020 – Jan 2021) from Google's public sample dataset to find out exactly where the other 99% went — and whether the leak is different for different users, products, or months.

The analysis was completed in BigQuery SQL and visualized in a one-page Tableau dashboard.

**At a glance:** GA4 public sample data · Nov 2020 – Jan 2021 · 4.3M events · 269,792 users · BigQuery SQL · Tableau

![One-page Tableau dashboard](dashboard/dashboard.png)

**Interactive dashboard:** [E-Commerce Analytics Dashboard on Tableau Public](https://public.tableau.com/views/E-CommerceAnalyticsDashboard_17960936660570/E-CommerceAnalyticsDashboard)

**Video walkthrough:** 6-minute dashboard tour below


https://github.com/user-attachments/assets/5332d5d9-293e-4579-b491-97f99ad17e64


## Table of Contents

- [Overview](#overview)
- [How I approached it](#how-i-approached-it)
- [Methodology](#methodology)
- [Key findings](#key-findings)
- [Business implications & what I would test next](#business-implications--what-i-would-test-next)
- [Tools and skills](#tools-and-skills)
- [Limitations](#limitations)
- [Repository contents](#repository-contents)

## How I approached it

I ran the analysis in six phases. The funnel (Phase 3) shows where buyers drop out; the phases around it check whether the data can be trusted, whether the leak differs by segment, whether users return, and which products and revenue movements sit behind the leak:

| Phase | Question it answers | Write-up | Main SQL |
|---|---|---|---|
| 1. Exploration | What does the data look like? | [`01_exploration_notes.md`](analysis/01_exploration_notes.md) | [`01_exploration.sql`](sql/01_exploration.sql) |
| 2. Data cleaning checks | Can the numbers be trusted? | [`02_data_cleaning_notes.md`](analysis/02_data_cleaning_notes.md) | [`02_data_cleaning_checks.sql`](sql/02_data_cleaning_checks.sql) |
| 3. Funnel analysis | Where do buyers drop out? | [`03_funnel_analysis.md`](analysis/03_funnel_analysis.md) | [`03_funnel_analysis.sql`](sql/03_funnel_analysis.sql) |
| 4. Segment analysis | Is the leak different by device or channel? | [`04_segment_analysis.md`](analysis/04_segment_analysis.md) | [`04_funnel_by_device.sql`](sql/04_funnel_by_device.sql), [`04_funnel_by_channel.sql`](sql/04_funnel_by_channel.sql) |
| 5. Cohort analysis | Do users come back? | [`05_cohort_analysis.md`](analysis/05_cohort_analysis.md) | [`05_cohort_retention.sql`](sql/05_cohort_retention.sql), [`05_purchase_cohort_retention.sql`](sql/05_purchase_cohort_retention.sql) |
| 6. Product & revenue | Which products leak, and what moved revenue? | [`06_product_revenue_analysis.md`](analysis/06_product_revenue_analysis.md) | [`06_product_view_to_cart.sql`](sql/06_product_view_to_cart.sql), [`06_product_gaps.sql`](sql/06_product_gaps.sql), [`06_revenue_decomposition.sql`](sql/06_revenue_decomposition.sql) |

Two strict, ordered (conditional) funnels anchor Phase 3. Events must happen in chronological order to count, preventing users who land directly on a checkout page from inflating the top of the funnel:

- **Main funnel:** page_view → view_item → add_to_cart → begin_checkout → purchase (30-day conversion window, counted per user)
- **Checkout sub-funnel:** begin_checkout → add_shipping_info → add_payment_info → purchase (single session, counted per session)

## Methodology

All queries run in BigQuery against `bigquery-public-data.ga4_obfuscated_sample_ecommerce`. Definitions were fixed before any funnel was built, because small choices change every number downstream:

- **Strict, ordered funnel** *(Phase 3).* A user counts at a step only after completing every earlier step, in order. The main funnel is counted per user; the checkout sub-funnel is counted per session, because checkout happens inside a single visit.
- **30-day window from each user's first page view** *(Phase 3).* A separate conversion-lag analysis showed about 95.3% of buyers purchase within 30 days of first visiting (a 7-day window would have cut roughly 19% of buyers).
- **Purchases are counted by purchase events, not by transaction_id** *(Phase 2).* The ID field is unreliable in this data: 450 purchase events carry no ID at all and 318 IDs appear more than once as a logging quirk.
- **Unattributed traffic is named, not dropped** *(Phases 2 and 4).* 42.2% of funnel entrants (113,925 of 269,792) arrive with placeholder source/medium values. They are grouped as Unattributed everywhere and excluded only from the channel comparison, where they carry no information.

### Data cleaning decisions

Raw GA4 data is nested and carries tracking quirks. Each issue below is stated as what I found, what I did, and why:

| Issue found | What I did | Why |
|---|---|---|
| Event parameters and items are nested arrays (`event_params`, `items`) | Unnested them in SQL to extract fields such as `transaction_id` and `item_name` per event | Nothing can be counted until the nested structure is flattened correctly |
| `transaction_id` is stored inconsistently in `string_value` and `int_value` | Checked for duplicates across both fields; confirmed these were a logging quirk, not double-counted purchases; counted purchases by event instead | Prevents both double-counting and silently dropping purchases with missing IDs |
| View/cart events carry SKU-style `item_id`s while purchase events carry numeric IDs | Grouped products by `item_name` instead of `item_id` | Repairs view-to-purchase rates that were broken by the ID mismatch |
| 24.9% of January's purchase events have no revenue value | Reported January revenue as a lower bound everywhere it appears | Keeps the missing data visible instead of presenting an understated number as exact |
| Placeholder traffic values: `(none)`, `<Other>`, `(data deleted)` | Grouped them as "Unattributed" rather than dropping them | Protects the total traffic count while excluding them from channel comparisons |

### What each query does

- **Phase 1 — Exploration:** profiles event volume and structure; unpacks the nested arrays to see what fields exist.
- **Phase 2 — Data cleaning checks:** validates transaction IDs, duplicate purchases, revenue completeness, and placeholder traffic values before any funnel is built.
- **Phase 3 — Funnel analysis:** builds the ordered main funnel per user (conditional aggregation over each user's event sequence) and the checkout sub-funnel per session; the conversion-lag query measures days from first page view to purchase and sets the 30-day window.
- **Phase 4 — Segment analysis:** reruns the main funnel sliced by entry device and by entry channel, so segment conversion can be compared step by step, not just overall.
- **Phase 5 — Cohort analysis:** groups users by first-visit month and tracks return visits and repeat purchases in later months.
- **Phase 6 — Product & revenue:** computes per-product view-to-cart and view-to-purchase rates to find high-traffic/low-conversion products, and decomposes monthly revenue change into users × buyer share × revenue per buyer.

The dashboard's seven panels are drawn from six of these queries; two dashboard-specific queries (Panel 5 scatter, Panel 7 revenue decomposition) and the conversion-lag query are in `sql/` as well. The exact data behind every panel is in `data/`.

## Key findings

Findings below combine all six phases. Each is tagged with the phase it came from.

**1. The biggest leak is the product page.** *(Phase 3 — Funnel analysis)*
Of 60,503 users who viewed a product, only 17.64% added anything to the cart (10,674). Four out of five interested shoppers leave at this one step — it is the lowest step conversion in the funnel by a wide margin.

![Main funnel](dashboard/panel1_main_funnel.png)

**2. Checkout loses most of its remaining buyers at the first form.** *(Phase 3 — Funnel analysis)*
Of 11,106 checkout sessions, only 38.19% entered shipping information — a 61.8% step drop-off. Sessions that pass that step convert well (67.09% of those who enter payment information complete the purchase).

![Checkout sub-funnel](dashboard/panel3_checkout_subfunnel.png)

**3. The leak is identical everywhere.** *(Phase 4 — Segment analysis)*
Overall conversion is 0.84% on mobile, 0.80% on desktop, and 0.77% on tablet, and the view-to-cart step is the lowest for every device. By channel, referral converts best (0.86%), while paid search (CPC) converts at 0.78% — exactly the same as free organic search. No segment is broken; the shopping experience itself is.

![Funnel by device](dashboard/panel2_device_funnel.png)

**4. Almost nobody comes back.** *(Phase 5 — Cohort analysis)*
Only 5.86% of November's users returned in December, and 1.52% were still active in January. The store effectively gets one visit per customer, so the first-visit leaks above carry the whole business.

![Cohort retention](dashboard/panel6_retention.png)

**5. December's revenue growth was traffic, not conversion.** *(Phase 6 — Product & revenue)*
Revenue rose 11.28% in December (from $144,284 to $160,560). A decomposition (Revenue = Users × Buyer Share × Revenue per Buyer) shows that users grew 31.34% while buyer share fell 2.07% and revenue per buyer fell 13.68%. More visitors, each worth slightly less, produced the growth.

![Revenue decomposition](dashboard/panel7_revenue_decomposition.png)

**6. A small set of products holds most of the attention and almost none of the sales.** *(Phase 6 — Product & revenue)*
215 flagged products account for 88.1% of all product views but convert viewers to buyers at 0.32%, versus 2.32% for the rest of the catalogue. Yet carting itself is healthy store-wide: across the 290 products with 500+ viewers, the median product turns 24.51% of its viewers into cart adds. The break is after the cart, not at it — the 20 most-viewed products (including Super G Unisex Joggers and Google Navy Speckled Tee) add to cart at normal rates (23–25%) but convert to purchase at under 1%, suggesting a post-cart tracking gap or technical failure on the highest-traffic items.

![Product view-to-cart vs view-to-purchase](dashboard/panel5_product_scatter.png)

![View-to-cart distribution across products](dashboard/panel4_view_to_cart_distribution.png)

## Business implications & what I would test next

Read together, the six findings describe one business problem: the store buys traffic (December growth came from 31% more users), gives each visitor exactly one chance (94% never return), and loses most of them at the product page and the first checkout form — equally on every device and channel, including the traffic it pays for. Fixing segments will not help; fixing the two leak steps and the first visit will.

Each test below targets one finding, with a clean primary metric and a verified baseline from this analysis:

1. **Product page → add to cart** *(Finding 1).* The largest, cheapest win available. Test clearer purchase actions and trust information on the product page. Primary metric: view-to-cart step conversion against the 17.64% baseline.
2. **Checkout's first step** *(Finding 2).* Test a shorter shipping step — fewer fields, guest checkout emphasis, progress shown up front. Primary metric: begin-checkout → shipping step conversion against the 38.19% baseline.
3. **Audit post-cart tracking on the top-20 products before redesigning anything** *(Finding 6).* These products cart at normal rates but purchase at under 1%. If this is a tracking gap, every product decision made from this data is wrong; if it is a real failure, it is the highest-traffic revenue leak in the store. This is a measurement check, not an A/B test, and it should come first.
4. **Treat the first visit as the only visit** *(Finding 4).* With 5.86% returning in month two, retention programs have almost no audience. Test first-visit capture (email signup incentive, remarketing pool) so a leaked visit is not a lost customer. Primary metric: share of first-time visitors captured for a second contact.
5. **Question paid search spend** *(Findings 3 and 5).* CPC converts at 0.78%, identical to free organic search, while growth is already traffic-led and revenue per buyer is falling. Before buying more traffic, test reallocating part of that budget to the product-page fix in test 1. Primary metric: revenue per session by channel.

## Tools and skills

BigQuery SQL (window functions, conditional aggregation, cohort and funnel logic) · Tableau (dashboard design) · GA4 event data · Funnel analysis · Cohort retention analysis · Data quality validation

## Limitations

- This is Google's public sample dataset for a demo store, not a live business; the patterns are real, the commercial stakes are illustrative.
- Only three months of data (Nov 2020 – Jan 2021), which includes the holiday season — December's traffic growth should not be read as a normal month.
- January revenue is a lower bound: 300 of January's purchase events (24.9% of that month's purchase events) were recorded with no value, so January's true revenue is higher than the $57,361 shown.
- 42.2% of entrants are Unattributed, so channel conclusions rest on the remaining 57.8% of traffic.

## Repository contents

- `sql/` — all 13 queries: the phase queries above, the conversion-lag analysis, and the two dashboard queries
- `analysis/` — the six phase write-ups, each with its findings and its SQL
- `data/` — the seven CSV extracts that feed the dashboard, one per panel
- `dashboard/` — the full dashboard image plus the seven individual panel images used in the findings above (the packaged Tableau workbook can be downloaded from the Tableau Public page)
- The video walkthrough is embedded at the top of this README (hosted by GitHub as an attachment, not stored in the repository files)

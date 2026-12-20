# Recallio Energy Auditor — price

Approved by Vivek on 20/12/2026. Applies to the BEE Energy Auditor app only.
LSS and USS prices are fixed and are not changed here. It replaces the Basic,
Standard and Premium plans, which were never on sale.

- The first 20 cards of every paper are free.
- **₹999, paid once, opens everything in all four papers.** No subscription
  and no end date: a learner who reschedules the exam changes the date in the
  app and keeps the course.
- Anyone who bought a paper earlier (₹1,000) has the full course.

The price lives in `apps/energy_app/lib/config.dart` (`CoursePricing.price`).

## Play products (one-time, managed)

| Product id | Price |
|---|---|
| `full_course` | ₹999 |
| `full_course_off10` | ₹899 |
| `full_course_off25` | ₹749 |
| `full_course_off50` | ₹500 |
| `full_course_off75` | ₹250 |
| `full_course_off90` | ₹100 |
| `full_course_off99` | ₹10 |

Only `full_course` is needed to start; the others are for discount coupons.

The old `paper_N` and `paper_N_offPP` products stay accepted by the server so
earlier app versions and restores keep working.

## Coupons

- A discount code (`discount_pct` set) gives that % off at checkout. The server
  accepts the coupon price only against a coupon claim of that % made in the
  last 24 hours, and counts a use once.
- An opening code (no `discount_pct`, for reviewers and admins) opens the course.

## Setup steps (once)

1. Play Console → Monetize → In-app products: create and activate the products
   above. Deactivate any `paper_…`, `plan_…` and `up_…` products (do not delete
   them).
2. Run migration `apps/energy/supabase/migrations/0007_full_course.sql`.
3. Deploy the Edge Functions `em-play-verify` and `em-ai-help`.
4. Set the Supabase secrets `GOOGLE_PLAY_SA_JSON` (purchase checks) and
   `ANTHROPIC_API_KEY` (AI doubt help answers "not set up yet" until it is set).
5. Update the Play listing from `apps/energy_app/android/fastlane/metadata`.

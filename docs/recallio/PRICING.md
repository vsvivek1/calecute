# Recallio Energy Auditor — plans and prices

Approved by Vivek on 2026-11-29. Applies to the BEE Energy Auditor app only.
LSS and USS prices are fixed and are not changed here.

## Plans

All plans cover all four papers, are paid once (no subscription) and stay
open until the exam. The first 20 cards of every paper are free.

Vivek considered monthly subscriptions on 20/12/2026 and kept one-time plans.
Each plan also shows what it works out to per month until the learner's exam
date (₹199 is about ₹22 a month in December 2026), marked "Pay once".

| Plan | Price | Opens |
|---|---|---|
| Free | ₹0 | First 20 cards of each paper |
| Basic | ₹199 | Every daily study card, day quiz (5 questions after the day's cards) |
| Standard | ₹449 | Basic + full model tests (50 questions, 60 min, one paper), revision weeks, mistakes list |
| Premium (best value) | ₹499 | Standard + AI doubt help (30 a day), 2-day cram mode, step-by-step numerical solutions, past papers with answers, weekly report |

The table lives in code as `PlanFeature` (`packages/recallio_core/lib/src/access/plans.dart`).
Change it there and every screen follows.

## Upgrades

An upgrade costs the difference and is accepted only from a learner who
already has the lower plan (checked in `em_record_plan_purchase`).

| From → to | Price | Play product |
|---|---|---|
| Basic → Standard | ₹250 | `up_basic_standard` |
| Basic → Premium | ₹300 | `up_basic_premium` |
| Standard → Premium | ₹50 | `up_standard_premium` |

Coupons do not apply to upgrades.

## Play products (one-time, managed)

| Product id | Price |
|---|---|
| `plan_basic` | ₹199 |
| `plan_standard` | ₹449 |
| `plan_premium` | ₹499 |
| `plan_<tier>_off10` | 10% off: ₹179 / ₹404 / ₹449 |
| `plan_<tier>_off25` | 25% off: ₹149 / ₹337 / ₹374 |
| `plan_<tier>_off50` | 50% off: ₹100 / ₹225 / ₹250 |
| `plan_<tier>_off75` | 75% off: ₹50 / ₹112 / ₹125 |
| `plan_<tier>_off90` | 90% off: ₹20 / ₹45 / ₹50 |
| `plan_<tier>_off99` | 99% off: ₹2 / ₹4 / ₹5 |
| `up_basic_standard`, `up_basic_premium`, `up_standard_premium` | ₹250 / ₹300 / ₹50 |

`<tier>` is `basic`, `standard` or `premium`. Coupon prices are the plan price
less the discount, rounded to the nearest rupee (`CoursePricing.discounted`);
check each against the app's plans sheet before saving it in Play Console.
Google's minimum price may block the 99% products; leave those out if so.

The old `paper_N` and `paper_N_offPP` products stay accepted by the server
so earlier app versions and restores keep working. Anyone who bought a paper
(or redeemed an opening coupon) has Premium.

## Coupons

- A discount code (`discount_pct` set) gives that % off a new plan at checkout.
  The server accepts the coupon price only against a coupon claim of that
  % made in the last 24 hours, and counts a use once.
- An opening code (no `discount_pct`, for reviewers and admins) opens Premium.

## Setup steps (once)

1. Play Console → Monetize → In-app products: create the products above
   (prices in INR) and activate them. Deactivate `paper_1`…`paper_4` and their
   `_off` versions so new buyers see only plans (do not delete them).
2. Run migration `apps/energy/supabase/migrations/0007_plans.sql`.
3. Deploy the Edge Functions `em-play-verify` and `em-ai-help`.
4. Set the Supabase secret `ANTHROPIC_API_KEY` (AI doubt help answers
   "not set up yet" until it is set).
5. Update the Play listing from `apps/energy_app/android/fastlane/metadata`.

# Recallio Energy Auditor — plans and prices

Monthly prices approved by Vivek on 20/12/2026 (they replace the one-time plans
of 29/11/2026, which were never on sale). Applies to the BEE Energy Auditor app
only. LSS and USS prices are fixed and are not changed here.

## Plans

All plans cover all four papers and are paid every month through Google Play.
A plan is open while it is paid for. The first 20 cards of every paper are free.

| Plan | Price a month | Opens |
|---|---|---|
| Free | ₹0 | First 20 cards of each paper |
| Basic | ₹199 | Every daily study card, day quiz (5 questions after the day's cards) |
| Standard | ₹449 | Basic + full model tests (50 questions, 60 min, one paper), revision weeks, mistakes list |
| Premium (best value) | ₹499 | Standard + AI doubt help (30 a day), 2-day cram mode, step-by-step numerical solutions, past papers with answers, weekly report |

The table lives in code as `PlanFeature` (`packages/recallio_core/lib/src/access/plans.dart`).
Change it there and every screen follows.

## Cancelling, failed payments and upgrades

- Cancelled: the plan stays open to the end of the paid month, then closes.
- Payment fails: Google's grace period applies (set in Play Console), then the
  plan closes. Study progress is kept.
- Upgrade: opens at once. Google charges the difference for the days left in
  the month; the payment date stays the same and the new price follows.
- Downgrade: cancel in Google Play, then buy the lower plan when it ends.
- Paper buyers from earlier versions and opening coupons have Premium with no
  end date.

The server asks Google again (`em-play-verify` with `refresh`) when a date has
passed or a day has gone by since the last check, each time the app starts. A
renewing plan stays open one extra day on the server, and a phone with no
internet keeps it three days, while the renewal is being read.

## Play subscriptions

Create three subscriptions, each with one auto-renewing base plan billed
monthly (base plan id `monthly`):

| Product id | Price a month |
|---|---|
| `sub_basic` | ₹199 |
| `sub_standard` | ₹449 |
| `sub_premium` | ₹499 |

Coupon offers, only needed if discount codes are used: on each base plan add a
**developer determined** offer per discount, with that % off for **one** month.

| Offer id | Basic | Standard | Premium |
|---|---|---|---|
| `off10` | ₹179 | ₹404 | ₹449 |
| `off25` | ₹149 | ₹337 | ₹374 |
| `off50` | ₹100 | ₹225 | ₹250 |
| `off75` | ₹50 | ₹112 | ₹125 |
| `off90` | ₹20 | ₹45 | ₹50 |
| `off99` | ₹2 | ₹4 | ₹5 |

Google's minimum price may block some offers; leave those out.

## Coupons

- A discount code (`discount_pct` set) gives that % off the first month of a
  new plan. The server accepts the offer only against a coupon claim of that %
  made in the last 24 hours, and counts a use once.
- An opening code (no `discount_pct`, for reviewers and admins) opens Premium.

## Setup steps (once, in this order)

1. Play Console → Monetize → Subscriptions: create and activate the three
   subscriptions above. Deactivate any `paper_…`, `plan_…` and `up_…` one-time
   products (do not delete them).
2. Run migrations `0007_plans.sql` and `0008_monthly_plans.sql`
   (`apps/energy/supabase/migrations`).
3. Deploy the Edge Functions `em-play-verify` and `em-ai-help`.
4. Set the Supabase secrets `GOOGLE_PLAY_SA_JSON` (its service account needs
   "View financial data" and "Manage orders and subscriptions" in Play Console)
   and `ANTHROPIC_API_KEY` (AI doubt help answers "not set up yet" until set).
5. Upload the new app version to Internal testing and buy each plan with a
   licence tester account (test months last 5 minutes).
6. Update the Play listing from `apps/energy_app/android/fastlane/metadata`.

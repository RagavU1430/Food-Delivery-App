# PG Food Production Readiness Upgrade

* **Author:** RagavU1430
* **Date:** 2026-11-28

## Overview

This brief defines the next major upgrade to move PG Food from its current prototype into a production Android and iOS application supporting 1,000 to 10,000 students. The target design returns authentication to Supabase Phone Auth backed by Twilio SMS OTP, locks constant daily subscription prices per meal slot (Breakfast, Lunch, Dinner) while letting the Admin set each day's dish, automates Razorpay UPI and Card wallet recharges with webhook verification, introduces an Admin-approved PG-exit cash-out workflow back to the user's payment source via Razorpay, and scales daily order creation and kitchen dispatch from owner-only delivery to delivery staff.

## Analysis

Review across the current codebase ([001_phase1_schema.sql](file:///C:/Users/Ragav%20U/OneDrive/Desktop/Ragav%20Folder/Projects/Food%20Delivery%20App/backend/supabase/migrations/001_phase1_schema.sql) through [005_mobile_password_only_auth.sql](file:///C:/Users/Ragav%20U/OneDrive/Desktop/Ragav%20Folder/Projects/Food%20Delivery%20App/backend/supabase/migrations/005_mobile_password_only_auth.sql), Supabase Edge Functions, [supabase_repositories.dart](file:///C:/Users/Ragav%20U/OneDrive/Desktop/Ragav%20Folder/Projects/Food%20Delivery%20App/packages/shared/lib/src/repositories/supabase_repositories.dart), and the Flutter app) exposed five structural gaps against the 1,000-to-10,000 user production goal:

1. **Auth Split-Brain and Account Orphaning Risk:**
   Migration `005` dropped the foreign key from `profiles.id` to `auth.users(id)` and replaced Supabase JWTs with opaque `app_sessions` tokens stored in `SharedPreferences`. Meanwhile, Edge Functions such as `create-razorpay-order` still call `auth.getUser()`, and Row Level Security policies in `001`–`003` rely on `auth.uid()`. Switching directly back to Supabase Phone Auth OTP creates new `auth.users` UUIDs that will not match existing `005` `profiles.id` rows across six child tables unless linked cleanly.
   *Resolution:* Add a `profiles.auth_user_id` bridge column paired with a phone-matching re-link helper on first OTP login so existing test/early-pilot balances and orders remain intact without mutating primary keys across child tables. Guard the SMS OTP rollout behind a server-controlled `auth_feature_flags` setting so Twilio DLT approval delays in India do not lock users out.

2. **Coupled Subscription Price and Daily Dish Selection:**
   Today `meal_subscriptions` stores both `menu_item_id` and `daily_price`, and [menu_screen.dart](file:///C:/Users/Ragav%20U/OneDrive/Desktop/Ragav%20Folder/Projects/Food%20Delivery%20App/apps/student_app/lib/features/menu/screens/menu_screen.dart) uses `items.first` as a hidden anchor while `item_detail_sheet.dart` still shows per-dish subscription prices. When the Admin updates tomorrow's dish to a different item, existing subscribers stay tied to the old `menu_item_id`.
   *Resolution:* Introduce fixed `slot_plans` (one constant daily price per `meal_type`: `breakfast`, `lunch`, `dinner`) and a `daily_menus` schedule table mapping `(menu_date, meal_type)` to the Admin-chosen dishes. Generated `orders` snapshot the announced `dish_name`, `is_veg`, and `slot_price` at generation time so later menu edits never alter historical orders or past ledger records.

3. **Disconnected Razorpay Top-Ups and Multi-Payment PG-Exit Cash-Out:**
   `SupabaseWalletRepository.createRechargeOrder` bypasses `create-razorpay-order/index.ts` and creates pending rows via `app_create_recharge_request` for manual Admin approval. In addition, `razorpay-webhook/index.ts` lacks constant-time signature checks, currency/amount verification (`entity.amount === payment.amount * 100`), `refund.*` event handlers, and a client-triggered reconciliation endpoint when webhooks lag past daily order cutoff. Finally, standard Razorpay Refunds (`POST /v1/payments/:id/refund`) require targeting specific original `razorpay_payment_id` captures within Razorpay's refund window and cannot directly return manual cash adjustments (`payment_id IS NULL`).
   *Resolution:* Wire `razorpay_flutter` directly to `create-razorpay-order`, deploy `verify-razorpay-payment` alongside strict `razorpay-webhook` validation, and build a two-stage PG-exit cash-out flow: when a student submits an exit request, Postgres atomically freezes `frozen_balance`, pauses active subscriptions, and blocks double-spend against upcoming orders; on Admin verification, the backend allocates Razorpay Refunds newest-first across unrefunded `paid` captures (`amount - refunded_amount > 0`) and routes any cash-credited or expired remainder to an explicit manual/RazorpayX payout queue.

4. **Single-Transaction Order Loop and Flat Admin Queries at 10k Scale:**
   `generate_daily_orders_for_date` processes all subscriptions in one serial PL/pgSQL transaction while running `SUM(amount)` scans on `wallet_transactions`. At 10,000 users (up to 30,000 daily orders), a single synchronous transaction risks Postgres statement timeouts and Edge Function timeouts. At the same time, `app_admin_fetch_dashboard` fetches unpaginated user/subscription lists and silently truncates `orders` at `LIMIT 150`.
   *Resolution:* Add a materialized, row-locked `wallet_accounts(user_id, balance, frozen_balance)` updated inside ledger triggers/RPCs for O(1) balance checks; execute daily generation via a `daily_order_runs` job table and keyset-paginated chunks (`generate_daily_orders_chunk` in batches of 250); and replace the flat Admin list with a prep summary plus paginated PG/building-grouped dispatch cards ready for the owner now and `staff` driver assignment later.

5. **Push Notifications, Store Compliance, and Telemetry:**
   `profiles.fcm_token` holds only one device token, push alerts are never dispatched outside the `notifications` table, Android release builds still use debug signing (`build.gradle.kts`), Android (`com.pgfood.pg_food_student`) and iOS (`com.pgfood.pgFoodStudent`) identifiers differ, and the app lacks in-app Account Deletion (required by Google Play and Apple App Store) and crash telemetry.
   *Resolution:* Move push tokens into a multi-device `device_tokens` table fed by Firebase Messaging (`notification_outbox` worker for low-balance, skipped-meal, and delivery alerts), configure production Android upload keystore and iOS APNs/TestFlight signing, align bundle IDs if needed before first upload, publish legal URLs, and add Account Deletion that anonymizes PII while keeping financial ledger records intact.

* **Ideal Final Result:** Students sign in with phone OTP (with zero loss of existing balances), pay via Razorpay UPI/Card, see the Admin's exact meal each day at a predictable fixed slot price, receive meals reliably at 10k-user scale through owner-led and future staff dispatch, and recover unused online wallet funds safely upon PG exit without double-spending.

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * Migrate back to Supabase Phone Auth with Twilio SMS OTP, India DLT compliance toggle, and lossless phone-based re-linking of existing `005` accounts.
  * Separate constant per-slot subscription pricing (`slot_plans`) from daily Admin-selected menus (`daily_menus`), snapshotting meal details onto each generated order.
  * Full Razorpay UPI/Card recharge loop (`razorpay_flutter`, Edge Functions, webhook + synchronous reconciliation) and Admin-approved PG-exit refund allocation via Razorpay Refunds (+ fallback queue for non-Razorpay/expired balances).
  * Materialized `wallet_accounts`, chunked `pg_cron` daily order generation, and PG/building-grouped Admin kitchen dispatch with `staff` role hooks ready for future drivers.
  * Multi-device FCM/APNs push alerts, Sentry/Crashlytics observability, production Android/iOS signing, and Play Store / App Store Account Deletion + policy compliance.
* **Out-of-Scope Non-Goals:**
  * Standalone Rider/Driver Flutter app (owner handles prep/delivery initially; `staff` dispatch uses role-gated views later).
  * Variable à-la-carte ordering or multi-vendor kitchen support.
  * Unapproved self-serve instant wallet withdrawals (all PG-exit refunds require Admin verification).
  * Dark mode UI (`main.dart`) or a separate web-based Admin portal.

## Alternatives Weighed

1. **Overwrite `profiles.id = auth.uid()` in-place during OTP migration:** Rejected by design critique because six child tables foreign-key `profiles.id` with cascading deletes; bridging via `profiles.auth_user_id` prevents data corruption.
2. **Keep custom `app_credentials` / `app_sessions` permanently alongside Edge Functions:** Rejected because Supabase Edge Functions, Storage, and RLS already depend on `auth.uid()` JWTs.
3. **Assume one Razorpay payment covers the full PG-exit wallet balance:** Rejected because students top up incrementally (₹100–₹2,000) and spend daily, so exit refunds frequently span multiple past `razorpay_payment_id` captures or include cash adjustments.
4. **Compute wallet balances dynamically with `SUM(wallet_transactions)` inside 10k-user batch runs:** Rejected because ledger growth (~11M rows/year at 10k active students) degrades batch throughput inside row locks.
5. **Offset-based batch pagination (`OFFSET`/`LIMIT`) in daily order generation:** Rejected because concurrent activations shift offsets and cause skipped subscriptions; keyset cursor pagination on subscription `id` avoids gaps.

## Key Decisions & Staging for Next Steps

Before drafting the formal design document (`/egm-draft`), resolve these open decisions:

1. **Slot Price Changes:** If the Admin changes a slot's fixed daily price (for example, Breakfast ₹50 → ₹60), do active subscribers move to the new price automatically from tomorrow (with advance notification), or keep their original sign-up price until re-subscribing?
2. **PG-Exit Remainder & Fee Policy:** When part of an exiting student's wallet came from Admin cash adjustments (`payment_id IS NULL`) or captures older than Razorpay's refund window, should that remainder require RazorpayX Payouts or an Admin-recorded manual UPI/cash payout? Also, who absorbs Razorpay MDR/gateway fees on exit refunds?
3. **Today's Confirmed Orders on Exit:** If a student requests PG exit after today's meal cutoff while today's order is already confirmed and being cooked, should the withdrawable amount exclude today's locked meal charge?
4. **OTP Rollout & Legacy Fallback:** Should production launch require Twilio OTP exclusively on day 1 (blocked until TRAI DLT is approved), or keep a server-side feature flag allowing fallback during DLT/carrier ramp-up?
5. **App Identifiers:** Confirm unifying Android `applicationId` (`com.pgfood.pg_food_student`) and iOS `PRODUCT_BUNDLE_IDENTIFIER` (`com.pgfood.pgFoodStudent`) before first Google Play / App Store upload.

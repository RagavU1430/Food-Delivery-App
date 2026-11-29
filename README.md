<div align="center">

# 🍛 PG Food — Smart Hostel & PG Meal Subscription App

**Daily fixed-menu meal subscriptions with a prepaid wallet, next-day cancellation, delivery partner dispatch tracking, and a real-time admin control center.**

[![Flutter](https://img.shields.io/badge/Flutter-3.24%2B-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.4%2B-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Supabase](https://img.shields.io/badge/Supabase-Postgres%20%2B%20Edge%20Functions-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com)
[![Riverpod](https://img.shields.io/badge/State-Riverpod%202.6-00A8E8?style=for-the-badge)](https://riverpod.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-E1A729?style=for-the-badge)](LICENSE)

</div>

---

## ✨ Overview

**PG Food** is a cross-platform **Android & iOS** meal subscription platform built for PG and hostel residents. Students subscribe to daily fixed-menu plans (**Breakfast**, **Lunch**, **Dinner**), manage a prepaid wallet that only deducts upon verified delivery, skip tomorrow's meals before the cutoff window with zero charges, and reach Mess Support synced directly from Admin settings.

The workspace is structured as a modular monorepo:
- **`apps/student_app`** — Role-aware Flutter app (Student, Delivery Partner, and Admin flows)
- **`packages/shared`** — Shared domain models, local simulation engine (`LocalCommerceEngine`), and Supabase RPC repositories
- **`backend/supabase`** — Ordered PostgreSQL migrations (`001`–`011`), RLS policies, seed data, and Deno Edge Functions

---

## 🚀 Key Features by Role

<table>
<tr>
<td width="33%" valign="top">

### 🎓 Student Experience
- **Fast Mobile + Password Auth** — SHA-256 credential login, student onboarding, and email-OTP password recovery (`send-reset-code`).
- **Address-First Ordering** — Prompted PG/hostel address setup (`Room No`, `PG Name`, `Street`, `Area`, `Pincode`) with sticky CTA guidance.
- **Book-Turn Menu UI** — 3D page-turn switcher for **Breakfast**, **Lunch**, and **Dinner**, food descriptions, live order-window countdown banner, and **Macro Split** nutrition breakdown.
- **Flexible Daily Subscriptions** — Start Today or Start Tomorrow (`Ongoing`, `7 Days`, `30 Days`) + **Skip Tomorrow's Food** cancellation before cutoff.
- **Prepaid Wallet (Pay on Delivery)** — Starts at `₹0`; recharges via Razorpay/admin approval and deducts **only when marked Delivered**.
- **Live Mess Support Sync** — Profile screen automatically fetches the active Mess Support phone set by Admin.

</td>
<td width="33%" valign="top">

### 🛵 Delivery Partner (`/delivery`)
- **Dedicated Staff Route** — Role-based login (`UserRole.staff`) routes directly into the Delivery Partner console.
- **Live Dispatch Queues** — Filter between **Upcoming**, **Dispatched**, **Delivered**, and **All** orders.
- **Timestamped Milestones** — One-tap **Order Dispatched** and **Delivered** confirmation actions with live dispatch/delivery timestamps.
- **Atomic Wallet Deduction** — Marking an order **Delivered** triggers wallet settlement on the backend; marking **Not Delivered** cancels with `₹0` deducted.

</td>
<td width="33%" valign="top">

### 🛡️ Admin Control Center (`/admin`)
- **Overview & Settings** — Generate daily subscription orders and update cutoff hours, wallet top-up min/max limits, and **Mess Support Phone** live for all users.
- **Menu CRUD & Toggles** — Add/edit dishes, toggle real-time availability, and manage fixed-menu slots.
- **Orders & Subscriptions** — Inspect student orders, subscription statuses, and fulfillment states.
- **Users, Wallets & Payments** — Adjust user wallet balances and approve recharge requests.
- **Admin Allowlist & Roles** — Dynamically promote/demote roles and manage root/authorized admin phone numbers.

</td>
</tr>
</table>

---

## 🎨 Visual Design System

Built on a unified Material 3 light theme using **Google Fonts (`Outfit`)** (`apps/student_app/lib/core/theme/`):

| Token | Hex | Usage |
| :--- | :--- | :--- |
| **Primary Mustard** | `#E1A729` | Primary buttons, active meal tabs, highlights |
| **Primary Dark** | `#7C5800` | Accent icons, interactive text, badges |
| **Primary Tint** | `#FCF6E8` | Warm header tint & banner surfaces |
| **Background** | `#FCF9F8` | App canvas & scaffold surface |
| **Card Surface** | `#FFFFFF` | Elevated dish tiles, sheets & cards |
| **Text Primary / Secondary** | `#222222` / `#6B6B6B` | High-contrast readable typography |
| **Semantic Success / Error** | `#006E2F` / `#BA1A1A` | Pure Veg indicators, delivery & balance alerts |

---

## 🏗️ Architecture & Repository Layout

```text
Food Delivery App/
├── apps/
│   └── student_app/
│       ├── lib/
│       │   ├── core/               # Theme, GoRouter routes, Riverpod providers, env constants
│       │   ├── features/
│       │   │   ├── admin/          # 5-tab Admin Control Center
│       │   │   ├── auth/           # Splash, Login, Registration, Email-OTP Forgot Password
│       │   │   ├── delivery/       # Delivery Partner dashboard (/delivery)
│       │   │   ├── menu/           # Home menu, page-turn switcher, Macro Split, item sheet
│       │   │   ├── navigation/     # Bottom navigation shell (MainShellScreen)
│       │   │   ├── orders/         # Active plans, order history, Skip Tomorrow sheet
│       │   │   ├── profile/        # Student profile, PG address setup, live Mess Support
│       │   │   └── wallet/         # Prepaid wallet, recharge & transaction ledger
│       │   └── widgets/            # Shared Stitch top bar, animations, buttons & inputs
│       └── test/                   # Widget & LocalCommerceEngine test suites (20 tests)
├── packages/
│   └── shared/                     # Models, AuthSecurity, Validators, LocalCommerceEngine & Supabase repos
├── backend/
│   └── supabase/
│       ├── migrations/             # 001 through 011 SQL schema, RLS & RPC migrations
│       ├── functions/              # 5 Deno Edge Functions (Razorpay, order gen, cancel, email OTP)
│       └── seed.sql                # Initial fixed menu & platform settings seed
├── .env.example                    # Environment configuration template
└── PG Food App Product Requirements Document.pdf
```

---

## 🗄️ Supabase Backend Stack

### SQL Migrations (`backend/supabase/migrations/`)

| Migration | Purpose |
| :--- | :--- |
| `001_phase1_schema.sql` | Core `profiles`, `delivery_addresses`, `menu_items`, `settings` tables & RLS |
| `002_subscriptions_wallet_orders.sql` | Prepaid wallet ledger, `meal_subscriptions`, `meal_orders`, daily order & cancel RPCs |
| `003_admin_panel_and_otp.sql` | Admin allowlist, dashboard RPCs, menu/order/wallet management |
| `004_phone_password_no_otp.sql` | Mobile number + password authentication setup |
| `005_mobile_password_only_auth.sql` | Session tokens (`app_sessions`), credentials (`app_credentials`), `app_admin_update_settings` |
| `006_sha_hashing_and_next_day_cancel.sql` | SHA-256 login digest alignment & atomic tomorrow meal skipping |
| `007_forgot_password_rpc.sql` | Password reset RPC scaffolding |
| `008_email_otp_password_reset.sql` | Email-based 6-digit OTP verification & password reset flow |
| `009_fix_wallet_balances_security_invoker.sql` | Security invoker fix for wallet balance views |
| `010_deduct_wallet_on_delivery.sql` | Defer wallet deduction from confirmation to verified delivery |
| `011_delivery_boy_workflow.sql` | Staff (`Delivery Partner`) role queries, `dispatched` state & dispatch/delivered timestamps |

### Edge Functions (`backend/supabase/functions/`)

- `create-razorpay-order` — Creates verified Razorpay wallet top-up orders within Admin min/max bounds
- `razorpay-webhook` — Verifies payment signatures and credits student wallet balances idempotently
- `generate-daily-orders` — Generates daily scheduled/confirmed orders from active subscriptions
- `cancel-order` — Enforces meal cutoff times and cancels scheduled orders safely
- `send-reset-code` — Delivers 6-digit email verification codes for password recovery

---

## ⚡ Getting Started

### Prerequisites
- **Flutter SDK** `3.24+` / **Dart** `3.4+`
- **Android Studio / SDK** (for Android builds) or **Xcode** (for iOS builds)
- Optional: A **Supabase** project with migrations `001`–`011` and `seed.sql` applied

### 1. Configure Environment Variables

Copy `.env.example` to `.env` in the repository root:

```bash
cp .env.example .env
```

```env
SUPABASE_URL=https://your-project-id.supabase.co
SUPABASE_ANON_KEY=your-supabase-anon-key
USE_MOCK_BACKEND=false
GOOGLE_MAPS_API_KEY=your-google-maps-api-key
```

> **Local Preview Mode:** Set `USE_MOCK_BACKEND=true` in `.env` (or pass `--dart-define=USE_MOCK_BACKEND=true`) to test offline using `LocalCommerceEngine` & `MockAuthRepository` without a live Supabase instance.

### 2. Install Dependencies & Run

```bash
cd apps/student_app
flutter pub get
flutter run --dart-define-from-file=../../.env
```

### 3. Run Static Analysis & Tests

```bash
# Shared Dart package
cd packages/shared
dart analyze

# Student Flutter app (20 widget & engine tests)
cd ../../apps/student_app
flutter analyze --no-fatal-infos
flutter test
```

### 4. Build Release Android APK

```bash
cd apps/student_app
flutter build apk --release --dart-define-from-file=../../.env
```

The release APK is generated at:
`apps/student_app/build/app/outputs/flutter-apk/app-release.apk`

---

## 🔐 Demo & Role Routing

| Role | Route | Purpose |
| :--- | :--- | :--- |
| **Student** (`customer`) | `/menu` | Browse fixed menu, manage PG address, subscribe, skip tomorrow, top up wallet |
| **Delivery Partner** (`staff`) | `/delivery` | Track upcoming deliveries, mark **Order Dispatched**, confirm **Delivered** |
| **Admin** (`admin`) | `/menu` (Admin Tab) / `/admin` | Manage menu, generate orders, approve top-ups, manage admins & **Mess Support** |

---

## 📄 License

Licensed under the [MIT License](LICENSE) © 2026 Ragav.

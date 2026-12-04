<div align="center">

# PG Food

**A meal subscription app for hostel and PG residents, with student, delivery, and admin experiences.**

[![Flutter](https://img.shields.io/badge/Flutter-3.24%2B-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.4%2B-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Supabase](https://img.shields.io/badge/Supabase-Postgres%20%2B%20Edge%20Functions-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com)
[![Riverpod](https://img.shields.io/badge/State-Riverpod%202.6-00A8E8?style=for-the-badge)](https://riverpod.dev)

[Quick start](#quick-start)

</div>

```mermaid
flowchart LR
    Admin["Admin<br/>Menus · cutoffs · settings"] --> Student["Student<br/>Choose meals · subscribe · skip"]
    Student --> Delivery["Delivery partner<br/>Dispatch · delivery confirmation"]
    Delivery --> Wallet["Wallet<br/>Settlement after verified delivery"]
```

Subscriptions are flexible: students can skip tomorrow's meals before the cutoff, and wallet charges settle only after delivery is verified.

---

## Product & roles

### Student · `/menu`

Browse the **Breakfast**, **Lunch**, and **Dinner** menus, choose a daily or multi-day subscription, and skip tomorrow before the cutoff. Students can review nutrition, manage their PG address, and use a prepaid wallet that settles only after delivery is confirmed.

### Delivery partner · `/delivery`

Work from live order queues and mark orders **Dispatched** or **Delivered**. Delivery updates are timestamped, and an order marked **Not Delivered** is cancelled without a wallet deduction.

### Admin · `/admin`

Manage fixed menus and availability, generate daily orders, configure cutoffs and wallet limits, review users and payments, and update Mess Support details. Admin controls are also available from the menu area.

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

# PG Food App (Phase 1: Login, Registration & Menu)

Cross-platform **Flutter** student mobile app (**Android & iOS**) with a shared Dart package and **Supabase** Postgres schema, built according to [PG Food App Product Requirements Document.pdf](PG%20Food%20App%20Product%20Requirements%20Document.pdf).

## Repository Layout

- `apps/student_app/` — Flutter app for Android and iOS (Material 3 custom light theme with Mustard `#E1A729` + White `#FFFFFF`, Poppins typography, Riverpod, GoRouter)
- `packages/shared/` — Shared models (`UserProfile`, `DeliveryAddress`, `MenuItem`) and repository interfaces (`SupabaseAuthRepository`, `SupabaseMenuRepository`, plus `MockAuthRepository` / `MockMenuRepository` for local preview)
- `backend/supabase/` — Phase 1 Postgres tables, RLS policies (`migrations/001_phase1_schema.sql`), and fixed menu seed (`seed.sql`)

## Getting Started (Step 1 from PRD Section 15)

1. **Install Flutter SDK** (3.24+ / Dart 3.4+) and Android Studio (plus Xcode / Codemagic for iOS builds).
2. **Generate native platform runner scaffolding** (keeps existing `lib/`, `AndroidManifest.xml`, `build.gradle.kts`, and `Info.plist` intact, while adding Gradle wrapper & Xcode `.xcodeproj`):
   ```bash
   cd apps/student_app
   flutter create . --platforms=android,ios --org com.pgfood --project-name pg_food_student
   flutter pub get
   ```
3. **Run in Local Preview Mode** (uses `MockAuthRepository` & `MockMenuRepository`, OTP `123456`):
   ```bash
   flutter run
   ```
   - Enter any 10-digit Indian number (`6-9xxxxxxxxx`) and OTP `123456` to walk through Registration → Menu.
   - Enter a number ending in `99999` with OTP `123456` to test the returning-student flow straight to Menu.
4. **Connect Live Supabase Backend**:
   - Run `backend/supabase/migrations/001_phase1_schema.sql` and `backend/supabase/seed.sql` in your Supabase SQL Editor.
   - Enable Phone OTP Auth in Supabase (with MSG91 or Twilio).
   - Run with `--dart-define`:
     ```bash
     flutter run --dart-define=USE_MOCK_BACKEND=false --dart-define=SUPABASE_URL=https://YOUR_ID.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
     ```
5. **Run Tests & Analyzer**:
   ```bash
   cd apps/student_app
   flutter analyze
   flutter test
   ```

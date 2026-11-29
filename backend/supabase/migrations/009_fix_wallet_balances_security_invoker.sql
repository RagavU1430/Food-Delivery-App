-- PG Food App - Phase 9 Migration:
-- Fix Supabase Security Advisor lint: "Security Definer View" on public.wallet_balances.
-- Setting security_invoker = true ensures Postgres enforces the querying user's
-- permissions and RLS policies on public.profiles and public.wallet_transactions
-- rather than the view creator's permissions.

alter view public.wallet_balances set (security_invoker = true);

-- Anonymous clients should never query wallet balances directly.
revoke all on public.wallet_balances from anon;

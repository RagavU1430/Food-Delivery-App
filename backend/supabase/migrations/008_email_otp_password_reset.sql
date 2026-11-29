-- PG Food App - Phase 8 Migration:
-- Email OTP password reset (codes hashed with SHA-256, verified before password update)

create extension if not exists "pgcrypto";

create table if not exists public.password_reset_codes (
  id uuid primary key default gen_random_uuid(),
  phone text not null,
  email text not null,
  code_hash text not null,
  attempts int not null default 0,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_password_reset_codes_phone_created
  on public.password_reset_codes (phone, created_at desc);

alter table public.password_reset_codes enable row level security;

-- Verifies the SHA-256 hash of the 6-digit email code before updating the password.
-- Only if the code matches an active, unused, unexpired record can the password be reset.
create or replace function public.mobile_verify_reset_code_and_change_password(
  p_phone text,
  p_code_hash text,
  p_new_password text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text;
  v_row public.password_reset_codes%rowtype;
  v_salt text;
  v_hash text;
begin
  if p_new_password is null or length(trim(p_new_password)) < 6 then
    raise exception 'Invalid password';
  end if;

  if p_code_hash is null or length(trim(p_code_hash)) <> 64 then
    raise exception 'Invalid verification code';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  select *
  into v_row
  from public.password_reset_codes
  where phone = v_phone
    and used_at is null
    and expires_at > now()
  order by created_at desc
  limit 1;

  if not found then
    raise exception 'Verification code expired or not requested';
  end if;

  if v_row.attempts >= 5 then
    raise exception 'Too many wrong attempts. Please request a new code.';
  end if;

  if v_row.code_hash <> lower(trim(p_code_hash)) then
    update public.password_reset_codes
    set attempts = attempts + 1
    where id = v_row.id;

    raise exception 'Invalid verification code';
  end if;

  if not exists (select 1 from public.app_credentials c where c.phone = v_phone) then
    raise exception 'Account not found';
  end if;

  update public.password_reset_codes
  set used_at = now()
  where id = v_row.id;

  v_salt := encode(gen_random_bytes(16), 'hex');
  v_hash := encode(digest(v_salt || ':' || trim(p_new_password), 'sha256'), 'hex');

  update public.app_credentials
  set password_salt = v_salt,
      password_hash = v_hash,
      hash_algo = 'sha256'
  where phone = v_phone;

  -- Invalidate existing sessions so user signs in cleanly with the new password.
  delete from public.app_sessions s
  using public.app_credentials c
  where c.phone = v_phone
    and s.user_id = c.user_id;

  return true;
end;
$$;

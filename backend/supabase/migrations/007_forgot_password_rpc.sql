-- PG Food App - Phase 7 Migration:
-- Forgot-password RPCs: mobile_phone_exists & mobile_change_password (salted SHA-256)

create extension if not exists "pgcrypto";

create or replace function public.mobile_phone_exists(
  p_phone text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text;
begin
  if p_phone is null or length(trim(p_phone)) < 10 then
    return false;
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  return exists (
    select 1
    from public.app_credentials c
    where c.phone = v_phone
  );
end;
$$;

create or replace function public.mobile_change_password(
  p_phone text,
  p_new_password text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text;
  v_salt text;
  v_hash text;
begin
  if p_new_password is null or length(trim(p_new_password)) < 6 then
    raise exception 'Invalid password';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  if not exists (select 1 from public.app_credentials c where c.phone = v_phone) then
    raise exception 'Account not found';
  end if;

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

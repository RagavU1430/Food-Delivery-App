-- PG Food App - Phase 4 Migration:
-- Phone + Real Email + Password Auth (No OTP) while automatically promoting
-- allowlisted admin mobile numbers (+919360376757, +919965681054, etc.).

create or replace function public.resolve_auth_user_phone(
  p_phone text,
  p_email text,
  p_meta jsonb
)
returns text
language plpgsql
immutable
as $$
declare
  v_raw text;
begin
  v_raw := nullif(trim(coalesce(p_phone, '')), '');
  if v_raw is null then
    v_raw := nullif(trim(coalesce(p_meta ->> 'phone', '')), '');
  end if;
  if v_raw is null then
    return null;
  end if;
  return public.normalize_indian_phone(v_raw);
exception when others then
  return null;
end;
$$;

create or replace function public.trg_auth_user_bootstrap_admin()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
begin
  v_phone := public.resolve_auth_user_phone(new.phone, new.email, new.raw_user_meta_data);
  if v_phone is null then
    return new;
  end if;

  if exists (select 1 from public.admin_allowlist a where a.phone = v_phone) then
    insert into public.profiles (id, name, phone, email, role, is_active)
    values (
      new.id,
      coalesce(nullif(trim(new.raw_user_meta_data ->> 'name'), ''), 'PG Food Admin'),
      v_phone,
      coalesce(new.email, ''),
      'admin',
      true
    )
    on conflict (id) do update
      set role = 'admin',
          is_active = true,
          email = case
            when nullif(trim(public.profiles.email), '') is null then coalesce(excluded.email, '')
            else public.profiles.email
          end;
  end if;
  return new;
end;
$$;

create or replace function public.ensure_current_user_profile()
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_auth_phone text;
  v_auth_email text;
  v_auth_meta jsonb;
  v_phone text;
  v_profile public.profiles%rowtype;
  v_is_allowlisted boolean := false;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  select u.phone, coalesce(u.email, ''), coalesce(u.raw_user_meta_data, '{}'::jsonb)
  into v_auth_phone, v_auth_email, v_auth_meta
  from auth.users u
  where u.id = v_uid;

  v_phone := public.resolve_auth_user_phone(v_auth_phone, v_auth_email, v_auth_meta);

  if v_phone is not null then
    select exists(select 1 from public.admin_allowlist a where a.phone = v_phone)
    into v_is_allowlisted;
  end if;

  select * into v_profile from public.profiles where id = v_uid;

  if not found then
    if v_is_allowlisted then
      insert into public.profiles (id, name, phone, email, role, is_active)
      values (v_uid, 'PG Food Admin', v_phone, v_auth_email, 'admin', true)
      returning * into v_profile;
    end if;
    return v_profile;
  end if;

  if v_is_allowlisted and v_profile.role <> 'admin' then
    update public.profiles
    set role = 'admin',
        is_active = true
    where id = v_uid
    returning * into v_profile;
  end if;

  return v_profile;
end;
$$;

-- Look up the Supabase Auth email linked to a mobile number for Phone + Password Sign In
create or replace function public.lookup_auth_email_by_phone(p_phone text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
  v_email text;
begin
  v_phone := public.normalize_indian_phone(p_phone);

  select u.email into v_email
  from auth.users u
  left join public.profiles p on p.id = u.id
  where (
    p.phone = v_phone
    or public.resolve_auth_user_phone(u.phone, u.email, u.raw_user_meta_data) = v_phone
  )
    and nullif(trim(coalesce(u.email, '')), '') is not null
  order by u.created_at desc
  limit 1;

  if v_email is null then
    raise exception 'No account found for %. Tap Create Account first.', v_phone;
  end if;

  return v_email;
end;
$$;

grant execute on function public.ensure_current_user_profile() to authenticated;
grant execute on function public.lookup_auth_email_by_phone(text) to anon, authenticated;

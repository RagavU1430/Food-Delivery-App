-- PG Food App - Phase 3 Migration:
-- Real Supabase Admin Accounts (+919360376757, +919965681054),
-- Dynamic Admin Allowlist & Access Control, and Full Admin Control Center RPCs.

-- 1. Optional macro columns on menu_items so Admin edit supports full nutrition info
alter table public.menu_items
  add column if not exists carbs_g integer not null default 0 check (carbs_g >= 0),
  add column if not exists fat_g integer not null default 0 check (fat_g >= 0);

-- 2. Admin allowlist (bootstraps & tracks phone numbers allowed to hold admin access)
create table if not exists public.admin_allowlist (
  phone text primary key,
  note text not null default '',
  added_by uuid references public.profiles(id) on delete set null,
  is_root boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.admin_allowlist enable row level security;

create policy "Admins can view admin allowlist"
  on public.admin_allowlist for select
  using (public.is_admin());

create policy "Admins can manage admin allowlist"
  on public.admin_allowlist for all
  using (public.is_admin())
  with check (public.is_admin());

-- Helper to normalize 10-digit Indian mobile numbers or +91 numbers to E.164 (+91XXXXXXXXXX)
create or replace function public.normalize_indian_phone(p_raw text)
returns text
language plpgsql
immutable
as $$
declare
  v_digits text;
begin
  v_digits := regexp_replace(coalesce(p_raw, ''), '[^0-9]', '', 'g');
  if length(v_digits) = 10 then
    return '+91' || v_digits;
  elsif length(v_digits) = 12 and left(v_digits, 2) = '91' then
    return '+' || v_digits;
  elsif coalesce(p_raw, '') ~ '^\+[1-9][0-9]{7,14}$' then
    return trim(p_raw);
  end if;
  raise exception 'Invalid mobile number format. Enter a 10-digit number or E.164 phone.';
end;
$$;

-- Seed initial valid root admin numbers (9360376757 and 9965681054)
insert into public.admin_allowlist (phone, note, is_root)
values
  ('+919360376757', 'Primary Root Admin', true),
  ('+919965681054', 'Secondary Root Admin', true)
on conflict (phone) do update
  set is_root = excluded.is_root;

-- Promote any existing matching profiles immediately
update public.profiles
set role = 'admin',
    is_active = true
where public.normalize_indian_phone(phone) in ('+919360376757', '+919965681054')
  and role <> 'admin';

-- Backfill profile rows for any matching users already present in auth.users
insert into public.profiles (id, name, phone, email, role, is_active)
select
  u.id,
  coalesce(nullif(trim(u.raw_user_meta_data ->> 'name'), ''), 'PG Food Admin'),
  public.normalize_indian_phone(u.phone),
  coalesce(u.email, ''),
  'admin',
  true
from auth.users u
where u.phone is not null
  and public.normalize_indian_phone(u.phone) in (select phone from public.admin_allowlist)
on conflict (id) do update
  set role = 'admin',
      is_active = true;

-- Trigger: ensure allowlisted phones receive role = 'admin' automatically upon profile insert
create or replace function public.trg_sync_profile_admin_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
begin
  if new.phone is not null and length(trim(new.phone)) > 0 then
    v_phone := public.normalize_indian_phone(new.phone);
    new.phone := v_phone;
    if exists (select 1 from public.admin_allowlist a where a.phone = v_phone) then
      new.role := 'admin';
      new.is_active := true;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_profiles_sync_admin on public.profiles;
create trigger trg_profiles_sync_admin
  before insert on public.profiles
  for each row
  execute function public.trg_sync_profile_admin_role();

-- Trigger on auth.users: auto-create profile with admin role whenever a whitelisted admin verifies OTP
create or replace function public.trg_auth_user_bootstrap_admin()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
begin
  if new.phone is null or length(trim(new.phone)) = 0 then
    return new;
  end if;

  begin
    v_phone := public.normalize_indian_phone(new.phone);
  exception when others then
    return new;
  end;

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
          is_active = true;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_auth_users_bootstrap_admin on auth.users;
create trigger trg_auth_users_bootstrap_admin
  after insert or update of phone on auth.users
  for each row
  execute function public.trg_auth_user_bootstrap_admin();

-- RPC called by app on login / session restore so allowlisted admins get an active admin profile immediately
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
  v_phone text;
  v_profile public.profiles%rowtype;
  v_is_allowlisted boolean := false;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  select u.phone, coalesce(u.email, '')
  into v_auth_phone, v_auth_email
  from auth.users u
  where u.id = v_uid;

  if v_auth_phone is not null and length(trim(v_auth_phone)) > 0 then
    v_phone := public.normalize_indian_phone(v_auth_phone);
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

grant execute on function public.ensure_current_user_profile() to authenticated;

-- Allow admins to update their own profile fields too (fix customer-only update check from 001)
drop policy if exists "Admins can update profiles" on public.profiles;
create policy "Admins can update profiles"
  on public.profiles for update
  using (public.is_admin())
  with check (public.is_admin());

-- Allow users to generate today's scheduled/confirmed order immediately when subscribing
create or replace function public.generate_my_daily_order(
  p_target_date date default current_date
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_sub record;
  v_order public.orders%rowtype;
  v_balance integer;
  v_daily_burn integer;
  v_address_id uuid;
  v_processed integer := 0;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  perform pg_advisory_xact_lock(hashtext(v_uid::text));

  for v_sub in
    select s.*, m.name as item_name
    from public.meal_subscriptions s
    join public.menu_items m on m.id = s.menu_item_id
    where s.user_id = v_uid
      and s.status = 'active'
      and s.start_date <= p_target_date
      and (s.end_date is null or s.end_date >= p_target_date)
  loop
    select id into v_address_id
    from public.addresses
    where user_id = v_uid
    order by is_default desc, created_at asc
    limit 1;

    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_uid, v_sub.id, v_address_id, v_sub.menu_item_id, v_sub.meal_type,
      1, v_sub.daily_price, v_sub.daily_price, p_target_date, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;

    select * into v_order
    from public.orders
    where user_id = v_uid
      and meal_type = v_sub.meal_type
      and order_date = p_target_date
    for update;

    if v_order.status = 'scheduled' then
      select coalesce(sum(amount), 0)::integer into v_balance
      from public.wallet_transactions
      where user_id = v_uid;

      if v_balance >= v_order.total then
        update public.orders
        set status = 'confirmed',
            confirmed_at = now(),
            failure_reason = null
        where id = v_order.id;

        insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
        values (
          v_uid,
          -v_order.total,
          'debit',
          v_order.id,
          format('%s subscription (%s)', initcap(v_sub.meal_type), v_sub.item_name),
          v_uid
        );

        v_balance := v_balance - v_order.total;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_uid,
          'daily_deduction',
          format('%s Confirmed', initcap(v_sub.meal_type)),
          format('₹%s deducted for %s (%s). Remaining balance: ₹%s.',
            v_order.total, v_sub.item_name, to_char(p_target_date, 'DD Mon'), v_balance)
        );

        select coalesce(sum(daily_price), 0)::integer into v_daily_burn
        from public.meal_subscriptions
        where user_id = v_uid and status = 'active';

        if v_daily_burn > 0 and v_balance < v_daily_burn then
          insert into public.notifications (user_id, type, title, body)
          values (
            v_uid,
            'low_balance',
            'Low Wallet Balance',
            format('Balance ₹%s is below your daily meal total (₹%s).', v_balance, v_daily_burn)
          );
        end if;
      else
        update public.orders
        set status = 'failed',
            failure_reason = 'Insufficient wallet balance'
        where id = v_order.id;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_uid,
          'insufficient_balance',
          format('%s Order Skipped', initcap(v_sub.meal_type)),
          format('Insufficient balance (₹%s) for ₹%s %s. Recharge wallet to confirm future meals.',
            v_balance, v_order.total, v_sub.meal_type)
        );
      end if;

      update public.meal_subscriptions
      set last_generated_date = greatest(coalesce(last_generated_date, p_target_date), p_target_date),
          updated_at = now()
      where id = v_sub.id;

      v_processed := v_processed + 1;
    end if;
  end loop;

  return v_processed;
end;
$$;

grant execute on function public.generate_my_daily_order(date) to authenticated;
grant execute on function public.cancel_meal_order(uuid, text) to authenticated;

-- 3. Admin Control Center RPCs (all gated strictly by public.is_admin())

create or replace function public.admin_list_users_with_balances()
returns table (
  id uuid,
  name text,
  phone text,
  email text,
  role text,
  is_active boolean,
  created_at timestamptz,
  balance integer,
  active_subscriptions integer,
  is_root_admin boolean
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  return query
  select
    p.id,
    p.name,
    p.phone,
    p.email,
    p.role,
    p.is_active,
    p.created_at,
    coalesce(wb.balance, 0)::integer as balance,
    (
      select count(*)::integer
      from public.meal_subscriptions ms
      where ms.user_id = p.id and ms.status = 'active'
    ) as active_subscriptions,
    exists(
      select 1 from public.admin_allowlist a
      where a.phone = p.phone and a.is_root = true
    ) as is_root_admin
  from public.profiles p
  left join public.wallet_balances wb on wb.user_id = p.id
  order by (case when p.role = 'admin' then 0 when p.role = 'staff' then 1 else 2 end), p.created_at desc;
end;
$$;

create or replace function public.admin_add_admin_phone(
  p_phone text,
  p_note text default ''
)
returns public.admin_allowlist
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
  v_row public.admin_allowlist%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  insert into public.admin_allowlist (phone, note, added_by, is_root)
  values (v_phone, coalesce(trim(p_note), ''), auth.uid(), false)
  on conflict (phone) do update
    set note = coalesce(nullif(trim(excluded.note), ''), public.admin_allowlist.note)
  returning * into v_row;

  -- Promote any existing profile with this phone immediately
  update public.profiles
  set role = 'admin',
      is_active = true
  where phone = v_phone;

  -- Backfill profile if user already exists in auth.users without profile row
  insert into public.profiles (id, name, phone, email, role, is_active)
  select
    u.id,
    coalesce(nullif(trim(u.raw_user_meta_data ->> 'name'), ''), 'PG Food Admin'),
    v_phone,
    coalesce(u.email, ''),
    'admin',
    true
  from auth.users u
  where u.phone is not null
    and public.normalize_indian_phone(u.phone) = v_phone
  on conflict (id) do update
    set role = 'admin',
        is_active = true;

  return v_row;
end;
$$;

create or replace function public.admin_remove_admin_phone(p_phone text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
  v_is_root boolean := false;
  v_caller_phone text;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  select phone into v_caller_phone from public.profiles where id = auth.uid();
  if v_caller_phone = v_phone then
    raise exception 'You cannot remove your own admin access while signed in';
  end if;

  select is_root into v_is_root from public.admin_allowlist where phone = v_phone;
  if coalesce(v_is_root, false) then
    raise exception 'Root admin numbers are protected';
  end if;

  delete from public.admin_allowlist where phone = v_phone;
  update public.profiles set role = 'customer' where phone = v_phone and role = 'admin';
  return true;
end;
$$;

create or replace function public.admin_set_user_role(
  p_target_user_id uuid,
  p_role text
)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target public.profiles%rowtype;
  v_is_root boolean := false;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if p_role not in ('customer', 'staff', 'admin') then
    raise exception 'Invalid role: %', p_role;
  end if;

  if p_target_user_id = auth.uid() and p_role <> 'admin' then
    raise exception 'You cannot demote your own currently signed-in admin account';
  end if;

  select * into v_target from public.profiles where id = p_target_user_id for update;
  if not found then
    raise exception 'User profile not found';
  end if;

  select exists(
    select 1 from public.admin_allowlist a where a.phone = v_target.phone and a.is_root = true
  ) into v_is_root;

  if v_is_root and p_role <> 'admin' then
    raise exception 'Root admin accounts cannot be demoted from the app';
  end if;

  update public.profiles
  set role = p_role
  where id = p_target_user_id
  returning * into v_target;

  if p_role = 'admin' then
    insert into public.admin_allowlist (phone, note, added_by, is_root)
    values (v_target.phone, 'Promoted via Admin Panel', auth.uid(), false)
    on conflict (phone) do nothing;
  else
    delete from public.admin_allowlist where phone = v_target.phone and is_root = false;
  end if;

  return v_target;
end;
$$;

create or replace function public.admin_toggle_user_active(
  p_target_user_id uuid,
  p_is_active boolean
)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target public.profiles%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if p_target_user_id = auth.uid() and not p_is_active then
    raise exception 'You cannot suspend your own account';
  end if;

  update public.profiles
  set is_active = p_is_active
  where id = p_target_user_id
  returning * into v_target;

  if not found then
    raise exception 'User profile not found';
  end if;

  return v_target;
end;
$$;

create or replace function public.admin_adjust_wallet(
  p_target_user_id uuid,
  p_amount integer,
  p_note text default 'Admin wallet adjustment'
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_balance integer;
  v_new_balance integer;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if p_amount = 0 then
    raise exception 'Adjustment amount cannot be zero';
  end if;

  perform pg_advisory_xact_lock(hashtext(p_target_user_id::text));

  select coalesce(sum(amount), 0)::integer into v_balance
  from public.wallet_transactions
  where user_id = p_target_user_id;

  v_new_balance := v_balance + p_amount;
  if v_new_balance < 0 then
    raise exception 'Insufficient balance (₹%) for deduction of ₹%', v_balance, abs(p_amount);
  end if;

  insert into public.wallet_transactions (user_id, amount, type, note, created_by)
  values (
    p_target_user_id,
    p_amount,
    'adjustment',
    coalesce(nullif(trim(p_note), ''), 'Admin wallet adjustment'),
    auth.uid()
  );

  insert into public.notifications (user_id, type, title, body)
  values (
    p_target_user_id,
    case when p_amount > 0 then 'recharge_success' else 'daily_deduction' end,
    case when p_amount > 0 then 'Wallet Credited by Admin' else 'Wallet Adjusted by Admin' end,
    format('%s ₹%s (%s). New balance: ₹%s.',
      case when p_amount > 0 then 'Added' else 'Deducted' end,
      abs(p_amount),
      coalesce(nullif(trim(p_note), ''), 'Admin adjustment'),
      v_new_balance)
  );

  return v_new_balance;
end;
$$;

create or replace function public.admin_approve_payment(p_payment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;
  return public.credit_wallet_from_payment(
    p_payment_id,
    'admin_verified_' || p_payment_id::text
  );
end;
$$;

create or replace function public.admin_set_subscription_status(
  p_subscription_id uuid,
  p_status text
)
returns public.meal_subscriptions
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sub public.meal_subscriptions%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if p_status not in ('active', 'paused', 'cancelled') then
    raise exception 'Invalid subscription status: %', p_status;
  end if;

  update public.meal_subscriptions
  set status = p_status,
      updated_at = now()
  where id = p_subscription_id
  returning * into v_sub;

  if not found then
    raise exception 'Subscription not found';
  end if;

  return v_sub;
end;
$$;

create or replace function public.admin_update_order_status(
  p_order_id uuid,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if p_status = 'cancelled' then
    return public.cancel_meal_order(p_order_id, 'Cancelled by admin');
  end if;

  if p_status not in ('scheduled', 'confirmed', 'delivered', 'failed') then
    raise exception 'Invalid order status: %', p_status;
  end if;

  update public.orders
  set status = p_status,
      confirmed_at = case when p_status = 'confirmed' and confirmed_at is null then now() else confirmed_at end,
      delivered_at = case when p_status = 'delivered' then now() else delivered_at end
  where id = p_order_id
  returning * into v_order;

  if not found then
    raise exception 'Order not found';
  end if;

  return jsonb_build_object('updated', true, 'status', v_order.status);
end;
$$;

create or replace function public.admin_generate_daily_orders(
  p_target_date date default current_date
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;
  return public.generate_daily_orders_for_date(p_target_date);
end;
$$;

grant execute on function public.admin_list_users_with_balances() to authenticated;
grant execute on function public.admin_add_admin_phone(text, text) to authenticated;
grant execute on function public.admin_remove_admin_phone(text) to authenticated;
grant execute on function public.admin_set_user_role(uuid, text) to authenticated;
grant execute on function public.admin_toggle_user_active(uuid, boolean) to authenticated;
grant execute on function public.admin_adjust_wallet(uuid, integer, text) to authenticated;
grant execute on function public.admin_approve_payment(uuid) to authenticated;
grant execute on function public.admin_set_subscription_status(uuid, text) to authenticated;
grant execute on function public.admin_update_order_status(uuid, text) to authenticated;
grant execute on function public.admin_generate_daily_orders(date) to authenticated;

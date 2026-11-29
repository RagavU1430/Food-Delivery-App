-- PG Food App - Phase 6 Migration:
-- 1. SHA-256 salted credential verification + SHA-256 hashed session tokens in DB.
-- 2. Always schedule tomorrow's meal order upon subscription activation/resume and
--    support multi-meal "Cancel Tomorrow's Food" matching the Stitch UI.

create extension if not exists "pgcrypto";

-- 1. Upgrade app_credentials to store per-user salt & hash algorithm
alter table public.app_credentials
  add column if not exists password_salt text not null default '',
  add column if not exists hash_algo text not null default 'bcrypt';

-- 2. Upgrade app_sessions so ONLY SHA-256 token_hash is persisted in Postgres
do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'app_sessions'
      and column_name = 'token'
  ) then
    alter table public.app_sessions add column if not exists token_hash text;

    update public.app_sessions
    set token_hash = encode(digest(token, 'sha256'), 'hex')
    where token_hash is null;

    alter table public.app_sessions drop constraint if exists app_sessions_pkey;
    alter table public.app_sessions alter column token_hash set not null;
    alter table public.app_sessions add primary key (token_hash);
    alter table public.app_sessions drop column token;
  end if;
end $$;

-- 3. Update token helpers to verify SHA-256(p_token) against app_sessions.token_hash
create or replace function public.session_user_id(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_active boolean;
  v_token_hash text;
begin
  if p_token is null or length(trim(p_token)) = 0 then
    raise exception 'Not authenticated. Please sign in.';
  end if;

  v_token_hash := encode(digest(p_token, 'sha256'), 'hex');

  select s.user_id, p.is_active
  into v_uid, v_active
  from public.app_sessions s
  join public.profiles p on p.id = s.user_id
  where s.token_hash = v_token_hash
    and s.expires_at > now();

  if not found then
    raise exception 'Session expired. Please sign in again.';
  end if;

  if not v_active then
    raise exception 'Account is suspended. Contact admin.';
  end if;

  return v_uid;
end;
$$;

create or replace function public.mobile_sign_out(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_token_hash text;
begin
  if p_token is not null and length(trim(p_token)) > 0 then
    v_token_hash := encode(digest(p_token, 'sha256'), 'hex');
    delete from public.app_sessions where token_hash = v_token_hash;
  end if;
  return true;
end;
$$;

-- 4. Salted SHA-256 mobile sign-up & sign-in (client sends SHA-256 credential digest)
create or replace function public.mobile_sign_up(
  p_phone text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text;
  v_uid uuid;
  v_is_admin boolean := false;
  v_raw_token text;
  v_token_hash text;
  v_salt text;
  v_hash text;
begin
  if p_password is null or length(trim(p_password)) < 6 then
    raise exception 'Invalid credentials';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  if exists (select 1 from public.app_credentials c where c.phone = v_phone) then
    raise exception 'Mobile number already registered';
  end if;

  select exists(select 1 from public.admin_allowlist a where a.phone = v_phone)
  into v_is_admin;

  v_salt := encode(gen_random_bytes(16), 'hex');
  v_hash := encode(digest(v_salt || ':' || trim(p_password), 'sha256'), 'hex');

  select id into v_uid from public.profiles where phone = v_phone limit 1;

  if v_uid is null then
    insert into public.profiles (name, phone, email, role, is_active)
    values (
      case when v_is_admin then 'PG Food Admin' else 'New Student' end,
      v_phone,
      '',
      case when v_is_admin then 'admin' else 'customer' end,
      true
    )
    returning id into v_uid;
  elsif v_is_admin then
    update public.profiles
    set role = 'admin',
        is_active = true
    where id = v_uid;
  end if;

  insert into public.app_credentials (user_id, phone, password_salt, password_hash, hash_algo)
  values (v_uid, v_phone, v_salt, v_hash, 'sha256');

  v_raw_token := encode(gen_random_bytes(32), 'hex');
  v_token_hash := encode(digest(v_raw_token, 'sha256'), 'hex');
  insert into public.app_sessions (token_hash, user_id) values (v_token_hash, v_uid);

  return public._build_auth_payload(v_raw_token, v_uid);
end;
$$;

create or replace function public.mobile_sign_in(
  p_phone text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text;
  v_cred public.app_credentials%rowtype;
  v_active boolean;
  v_is_admin boolean := false;
  v_raw_token text;
  v_token_hash text;
  v_check_sha text;
  v_matched boolean := false;
begin
  if p_password is null or length(trim(p_password)) < 6 then
    raise exception 'Wrong number or password';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  select * into v_cred from public.app_credentials where phone = v_phone;
  if not found then
    raise exception 'Wrong number or password';
  end if;

  if v_cred.hash_algo = 'sha256' then
    v_check_sha := encode(digest(v_cred.password_salt || ':' || trim(p_password), 'sha256'), 'hex');
    v_matched := (v_check_sha = v_cred.password_hash);
  else
    -- Compatibility check for earlier bcrypt prototype accounts if raw was stored
    v_matched := (crypt(p_password, v_cred.password_hash) = v_cred.password_hash);
  end if;

  if not v_matched then
    raise exception 'Wrong number or password';
  end if;

  select is_active into v_active from public.profiles where id = v_cred.user_id;
  if not coalesce(v_active, false) then
    raise exception 'Account suspended';
  end if;

  select exists(select 1 from public.admin_allowlist a where a.phone = v_phone)
  into v_is_admin;

  if v_is_admin then
    update public.profiles set role = 'admin', is_active = true where id = v_cred.user_id;
  end if;

  v_raw_token := encode(gen_random_bytes(32), 'hex');
  v_token_hash := encode(digest(v_raw_token, 'sha256'), 'hex');
  insert into public.app_sessions (token_hash, user_id) values (v_token_hash, v_cred.user_id);

  return public._build_auth_payload(v_raw_token, v_cred.user_id);
end;
$$;

-- 5. Schedule tomorrow's meal order automatically whenever a subscription is activated/resumed
create or replace function public.app_activate_subscription(
  p_token text,
  p_menu_item_id uuid,
  p_start_date date default current_date,
  p_end_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_item public.menu_items%rowtype;
  v_sub public.meal_subscriptions%rowtype;
  v_order public.orders%rowtype;
  v_balance integer;
  v_daily_burn integer;
  v_address_id uuid;
  v_tomorrow date := current_date + 1;
begin
  v_uid := public.session_user_id(p_token);

  select * into v_item from public.menu_items where id = p_menu_item_id;
  if not found then
    raise exception 'Menu item not found.';
  end if;

  insert into public.meal_subscriptions (
    user_id, meal_type, menu_item_id, daily_price, status, start_date, end_date, updated_at
  )
  values (
    v_uid, v_item.meal_type, v_item.id, v_item.price, 'active', p_start_date, p_end_date, now()
  )
  on conflict (user_id, meal_type) do update
    set menu_item_id = excluded.menu_item_id,
        daily_price = excluded.daily_price,
        status = 'active',
        start_date = excluded.start_date,
        end_date = excluded.end_date,
        updated_at = now()
  returning * into v_sub;

  select id into v_address_id
  from public.addresses
  where user_id = v_uid
  order by is_default desc, created_at asc
  limit 1;

  if p_start_date <= current_date then
    perform pg_advisory_xact_lock(hashtext(v_uid::text));

    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_uid, v_sub.id, v_address_id, v_sub.menu_item_id, v_sub.meal_type,
      1, v_sub.daily_price, v_sub.daily_price, p_start_date, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;

    select * into v_order
    from public.orders
    where user_id = v_uid and meal_type = v_sub.meal_type and order_date = p_start_date
    for update;

    if v_order.status = 'scheduled' then
      select coalesce(sum(amount), 0)::integer into v_balance
      from public.wallet_transactions where user_id = v_uid;

      if v_balance >= v_order.total then
        update public.orders
        set status = 'confirmed', confirmed_at = now(), failure_reason = null
        where id = v_order.id;

        insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
        values (
          v_uid, -v_order.total, 'debit', v_order.id,
          format('%s subscription (%s)', initcap(v_sub.meal_type), v_item.name),
          v_uid
        );

        v_balance := v_balance - v_order.total;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_uid, 'daily_deduction', format('%s Confirmed', initcap(v_sub.meal_type)),
          format('₹%s deducted for %s (%s). Remaining balance: ₹%s.',
            v_order.total, v_item.name, to_char(p_start_date, 'DD Mon'), v_balance)
        );

        select coalesce(sum(daily_price), 0)::integer into v_daily_burn
        from public.meal_subscriptions where user_id = v_uid and status = 'active';

        if v_daily_burn > 0 and v_balance < v_daily_burn then
          insert into public.notifications (user_id, type, title, body)
          values (
            v_uid, 'low_balance', 'Low Wallet Balance',
            format('Balance ₹%s is below your daily meal total (₹%s).', v_balance, v_daily_burn)
          );
        end if;
      else
        update public.orders
        set status = 'failed', failure_reason = 'Insufficient wallet balance'
        where id = v_order.id;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_uid, 'insufficient_balance', format('%s Order Skipped', initcap(v_sub.meal_type)),
          format('Insufficient balance (₹%s) for ₹%s %s. Recharge wallet to confirm future meals.',
            v_balance, v_order.total, v_sub.meal_type)
        );
      end if;

      update public.meal_subscriptions
      set last_generated_date = greatest(coalesce(last_generated_date, p_start_date), p_start_date),
          updated_at = now()
      where id = v_sub.id;
    end if;
  end if;

  -- Schedule tomorrow's preview order so students can immediately view/cancel next-day meals
  if v_sub.start_date <= v_tomorrow and (v_sub.end_date is null or v_sub.end_date >= v_tomorrow) then
    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_uid, v_sub.id, v_address_id, v_sub.menu_item_id, v_sub.meal_type,
      1, v_sub.daily_price, v_sub.daily_price, v_tomorrow, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;
  end if;

  return to_jsonb(v_sub) || jsonb_build_object('menu_items', jsonb_build_object('name', v_item.name));
end;
$$;

create or replace function public.app_set_subscription_status(
  p_token text,
  p_subscription_id uuid,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_sub public.meal_subscriptions%rowtype;
  v_name text;
  v_address_id uuid;
  v_tomorrow date := current_date + 1;
begin
  v_uid := public.session_user_id(p_token);
  if p_status not in ('active', 'paused', 'cancelled') then
    raise exception 'Invalid status';
  end if;

  update public.meal_subscriptions
  set status = p_status, updated_at = now()
  where id = p_subscription_id and user_id = v_uid
  returning * into v_sub;

  if not found then
    raise exception 'Subscription not found';
  end if;

  if p_status = 'active' and v_sub.start_date <= v_tomorrow and (v_sub.end_date is null or v_sub.end_date >= v_tomorrow) then
    select id into v_address_id
    from public.addresses where user_id = v_uid
    order by is_default desc, created_at asc limit 1;

    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_uid, v_sub.id, v_address_id, v_sub.menu_item_id, v_sub.meal_type,
      1, v_sub.daily_price, v_sub.daily_price, v_tomorrow, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;
  end if;

  select name into v_name from public.menu_items where id = v_sub.menu_item_id;
  return to_jsonb(v_sub) || jsonb_build_object('menu_items', jsonb_build_object('name', coalesce(v_name, 'Meal')));
end;
$$;

-- 6. Multi-meal Cancel Next-Day Food RPC (matching Stitch "Cancel Tomorrow's Food" modal)
create or replace function public.app_cancel_tomorrow_meals(
  p_token text,
  p_meal_types text[],
  p_target_date date default (current_date + 1),
  p_reason text default 'Going home / Weekend travel'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_meal text;
  v_sub record;
  v_order public.orders%rowtype;
  v_cutoff_hours integer := 2;
  v_slot_time text;
  v_slot_ts timestamptz;
  v_was_debited boolean := false;
  v_address_id uuid;
  v_results jsonb := '[]'::jsonb;
begin
  v_uid := public.session_user_id(p_token);

  if p_meal_types is null or array_length(p_meal_types, 1) is null then
    raise exception 'Select at least one meal to cancel';
  end if;

  select coalesce((value::text)::integer, 2) into v_cutoff_hours
  from public.settings where key = 'cutoff_hours';

  select id into v_address_id
  from public.addresses where user_id = v_uid
  order by is_default desc, created_at asc limit 1;

  foreach v_meal in array p_meal_types
  loop
    select s.*, m.name as item_name, m.is_veg
    into v_sub
    from public.meal_subscriptions s
    join public.menu_items m on m.id = s.menu_item_id
    where s.user_id = v_uid and s.meal_type = v_meal;

    if not found then
      continue;
    end if;

    select coalesce(value ->> v_meal, case v_meal when 'breakfast' then '08:00' when 'lunch' then '13:00' else '20:00' end)
    into v_slot_time
    from public.settings where key = 'slot_timings';

    v_slot_ts := ((p_target_date::text || ' ' || coalesce(v_slot_time, '08:00'))::timestamp at time zone 'Asia/Kolkata');

    if now() > (v_slot_ts - make_interval(hours => v_cutoff_hours)) then
      raise exception 'Cancellation cutoff has passed for %', initcap(v_meal);
    end if;

    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_uid, v_sub.id, v_address_id, v_sub.menu_item_id, v_meal,
      1, v_sub.daily_price, v_sub.daily_price, p_target_date, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;

    select * into v_order
    from public.orders
    where user_id = v_uid and meal_type = v_meal and order_date = p_target_date
    for update;

    if v_order.status in ('scheduled', 'confirmed') then
      select exists(
        select 1 from public.wallet_transactions
        where order_id = v_order.id and type = 'debit'
      ) into v_was_debited;

      update public.orders
      set status = 'cancelled',
          cancel_reason = p_reason,
          cancelled_at = now()
      where id = v_order.id
      returning * into v_order;

      if v_was_debited then
        insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
        values (
          v_uid, v_order.total, 'refund', v_order.id,
          format('Refund for cancelled %s (%s)', v_order.meal_type, to_char(v_order.order_date, 'DD Mon')),
          v_uid
        );
      end if;

      insert into public.notifications (user_id, type, title, body)
      values (
        v_uid, 'order_cancelled', format('%s Cancelled', initcap(v_order.meal_type)),
        case when v_was_debited then
          format('Cancelled %s for %s. ₹%s refunded to your wallet.', v_order.meal_type, to_char(v_order.order_date, 'DD Mon'), v_order.total)
        else
          format('Cancelled %s for %s. No wallet deduction made.', v_order.meal_type, to_char(v_order.order_date, 'DD Mon'))
        end
      );
    end if;

    v_results := v_results || jsonb_build_array(
      to_jsonb(v_order) || jsonb_build_object(
        'menu_items', jsonb_build_object('name', v_sub.item_name, 'is_veg', v_sub.is_veg)
      )
    );
  end loop;

  return v_results;
end;
$$;

grant execute on function public.app_cancel_tomorrow_meals(text, text[], date, text) to anon, authenticated;

-- PG Food App - Phase 5 Migration:
-- Mobile Number + Password Authentication ONLY (No Email Sign-In, No OTP).
-- Keeps strict Postgres security: bcrypt password hashes in pgcrypto, opaque 256-bit
-- session tokens in app_sessions, and token-authenticated RPCs for Wallet, Orders,
-- Subscriptions, and the Admin Panel.

create extension if not exists "pgcrypto";

-- 1. Decouple profiles.id from auth.users so mobile accounts live cleanly in public.profiles
alter table public.profiles drop constraint if exists profiles_id_fkey;
alter table public.profiles alter column id set default gen_random_uuid();
alter table public.profiles alter column email set default '';

-- Non-sensitive catalog/config reads
drop policy if exists "Authenticated users can read menu items" on public.menu_items;
drop policy if exists "Public can read menu items" on public.menu_items;
create policy "Public can read menu items"
  on public.menu_items for select
  using (true);

drop policy if exists "Authenticated users can read settings" on public.settings;
drop policy if exists "Public can read settings" on public.settings;
create policy "Public can read settings"
  on public.settings for select
  using (true);

-- 2. Credentials & Sessions tables (strictly locked: RLS on with zero client policies)
create table if not exists public.app_credentials (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  phone text not null unique,
  password_hash text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.app_sessions (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '30 days')
);

create index if not exists idx_app_sessions_user on public.app_sessions(user_id);

alter table public.app_credentials enable row level security;
alter table public.app_sessions enable row level security;

-- 3. Token validation helpers
create or replace function public.session_user_id(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_active boolean;
begin
  if p_token is null or length(trim(p_token)) = 0 then
    raise exception 'Not authenticated. Please sign in.';
  end if;

  select s.user_id, p.is_active
  into v_uid, v_active
  from public.app_sessions s
  join public.profiles p on p.id = s.user_id
  where s.token = p_token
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

create or replace function public.is_admin_session(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return exists (
    select 1 from public.profiles
    where id = v_uid and role = 'admin' and is_active = true
  );
end;
$$;

-- Helper: returns standard auth payload { token, user_id, profile, addresses }
create or replace function public._build_auth_payload(
  p_token text,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_profile public.profiles%rowtype;
  v_addresses jsonb;
begin
  select * into v_profile from public.profiles where id = p_user_id;

  select coalesce(jsonb_agg(to_jsonb(a) order by a.is_default desc, a.created_at asc), '[]'::jsonb)
  into v_addresses
  from public.addresses a
  where a.user_id = p_user_id;

  return jsonb_build_object(
    'token', p_token,
    'user_id', p_user_id,
    'profile', to_jsonb(v_profile),
    'addresses', v_addresses
  );
end;
$$;

-- 4. Mobile + Password Authentication RPCs (Zero Email, Zero OTP)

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
  v_token text;
  v_hash text;
begin
  if p_password is null or length(p_password) < 6 then
    raise exception 'Password must be at least 6 characters.';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  if exists (select 1 from public.app_credentials c where c.phone = v_phone) then
    raise exception 'Mobile number % is already registered. Please tap Sign In.', v_phone;
  end if;

  select exists(select 1 from public.admin_allowlist a where a.phone = v_phone)
  into v_is_admin;

  v_hash := crypt(p_password, gen_salt('bf'));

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

  insert into public.app_credentials (user_id, phone, password_hash)
  values (v_uid, v_phone, v_hash);

  v_token := encode(gen_random_bytes(32), 'hex');
  insert into public.app_sessions (token, user_id) values (v_token, v_uid);

  return public._build_auth_payload(v_token, v_uid);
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
  v_token text;
begin
  if p_password is null or length(p_password) < 6 then
    raise exception 'Password must be at least 6 characters.';
  end if;

  v_phone := public.normalize_indian_phone(p_phone);

  select * into v_cred from public.app_credentials where phone = v_phone;
  if not found then
    raise exception 'No account found for %. Tap Create Account first.', v_phone;
  end if;

  if crypt(p_password, v_cred.password_hash) <> v_cred.password_hash then
    raise exception 'Incorrect password for %.', v_phone;
  end if;

  select is_active into v_active from public.profiles where id = v_cred.user_id;
  if not coalesce(v_active, false) then
    raise exception 'Your account is suspended. Contact admin.';
  end if;

  select exists(select 1 from public.admin_allowlist a where a.phone = v_phone)
  into v_is_admin;

  if v_is_admin then
    update public.profiles set role = 'admin', is_active = true where id = v_cred.user_id;
  end if;

  v_token := encode(gen_random_bytes(32), 'hex');
  insert into public.app_sessions (token, user_id) values (v_token, v_cred.user_id);

  return public._build_auth_payload(v_token, v_cred.user_id);
end;
$$;

create or replace function public.mobile_restore_session(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_phone text;
begin
  v_uid := public.session_user_id(p_token);

  select phone into v_phone from public.profiles where id = v_uid;
  if v_phone is not null and exists(select 1 from public.admin_allowlist a where a.phone = v_phone) then
    update public.profiles set role = 'admin', is_active = true where id = v_uid;
  end if;

  return public._build_auth_payload(p_token, v_uid);
end;
$$;

create or replace function public.mobile_sign_out(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if p_token is not null and length(trim(p_token)) > 0 then
    delete from public.app_sessions where token = p_token;
  end if;
  return true;
end;
$$;

create or replace function public.mobile_complete_registration(
  p_token text,
  p_name text,
  p_label text,
  p_pg_name text,
  p_room_no text,
  p_street text,
  p_area text,
  p_landmark text,
  p_pincode text,
  p_lat double precision default null,
  p_lng double precision default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);

  update public.profiles
  set name = trim(p_name)
  where id = v_uid;

  update public.addresses
  set is_default = false
  where user_id = v_uid;

  insert into public.addresses (
    user_id, label, pg_name, room_no, street, area, landmark, pincode, lat, lng, is_default
  )
  values (
    v_uid,
    coalesce(nullif(trim(p_label), ''), 'PG'),
    trim(p_pg_name),
    trim(p_room_no),
    trim(p_street),
    trim(p_area),
    nullif(trim(coalesce(p_landmark, '')), ''),
    trim(p_pincode),
    p_lat,
    p_lng,
    true
  );

  return public._build_auth_payload(p_token, v_uid);
end;
$$;

create or replace function public.mobile_save_address(
  p_token text,
  p_id uuid,
  p_label text,
  p_pg_name text,
  p_room_no text,
  p_street text,
  p_area text,
  p_landmark text,
  p_pincode text,
  p_lat double precision,
  p_lng double precision,
  p_is_default boolean
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);

  if p_is_default then
    update public.addresses set is_default = false where user_id = v_uid;
  end if;

  if p_id is null then
    insert into public.addresses (
      user_id, label, pg_name, room_no, street, area, landmark, pincode, lat, lng, is_default
    )
    values (
      v_uid, coalesce(p_label, 'PG'), p_pg_name, p_room_no, p_street, p_area,
      nullif(trim(coalesce(p_landmark, '')), ''), p_pincode, p_lat, p_lng, p_is_default
    );
  else
    update public.addresses
    set label = coalesce(p_label, 'PG'),
        pg_name = p_pg_name,
        room_no = p_room_no,
        street = p_street,
        area = p_area,
        landmark = nullif(trim(coalesce(p_landmark, '')), ''),
        pincode = p_pincode,
        lat = p_lat,
        lng = p_lng,
        is_default = p_is_default
    where id = p_id and user_id = v_uid;
  end if;
  return true;
end;
$$;

create or replace function public.mobile_set_default_address(
  p_token text,
  p_address_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  update public.addresses set is_default = false where user_id = v_uid;
  update public.addresses set is_default = true where id = p_address_id and user_id = v_uid;
  return true;
end;
$$;

-- 5. User Commerce RPCs (Token-authenticated; strict per-user isolation)

create or replace function public.app_fetch_wallet_summary(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_balance integer;
  v_reserved integer;
  v_limits jsonb;
begin
  v_uid := public.session_user_id(p_token);

  select coalesce(sum(amount), 0)::integer into v_balance
  from public.wallet_transactions where user_id = v_uid;

  select coalesce(sum(total), 0)::integer into v_reserved
  from public.orders where user_id = v_uid and status = 'scheduled';

  select value into v_limits from public.settings where key = 'topup_limits';

  return jsonb_build_object(
    'balance', v_balance,
    'reserved', v_reserved,
    'limits', coalesce(v_limits, '{"min": 50, "max": 10000}'::jsonb)
  );
end;
$$;

create or replace function public.app_fetch_transactions(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return (
    select coalesce(jsonb_agg(to_jsonb(wt) order by wt.created_at desc), '[]'::jsonb)
    from public.wallet_transactions wt
    where wt.user_id = v_uid
  );
end;
$$;

create or replace function public.app_fetch_payments(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return (
    select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at desc), '[]'::jsonb)
    from public.payments p
    where p.user_id = v_uid
  );
end;
$$;

create or replace function public.app_create_recharge_request(
  p_token text,
  p_amount integer,
  p_method text default 'upi'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_limits jsonb;
  v_min integer := 50;
  v_max integer := 10000;
  v_payment public.payments%rowtype;
begin
  v_uid := public.session_user_id(p_token);

  select value into v_limits from public.settings where key = 'topup_limits';
  if v_limits is not null then
    v_min := coalesce((v_limits ->> 'min')::integer, 50);
    v_max := coalesce((v_limits ->> 'max')::integer, 10000);
  end if;

  if p_amount < v_min or p_amount > v_max then
    raise exception 'Recharge amount must be between ₹% and ₹%.', v_min, v_max;
  end if;

  insert into public.payments (user_id, razorpay_order_id, amount, payment_method, status)
  values (
    v_uid,
    'req_' || replace(gen_random_uuid()::text, '-', ''),
    p_amount,
    case when p_method in ('upi', 'card', 'netbanking') then p_method else 'upi' end,
    'created'
  )
  returning * into v_payment;

  return to_jsonb(v_payment);
end;
$$;

create or replace function public.app_fetch_notifications(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return (
    select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc), '[]'::jsonb)
    from (
      select * from public.notifications
      where user_id = v_uid
      order by created_at desc
      limit 50
    ) n
  );
end;
$$;

create or replace function public.app_mark_notifications_read(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  update public.notifications set is_read = true where user_id = v_uid and is_read = false;
  return true;
end;
$$;

create or replace function public.app_fetch_subscriptions(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return (
    select coalesce(
      jsonb_agg(
        to_jsonb(ms) || jsonb_build_object('menu_items', jsonb_build_object('name', m.name))
        order by ms.meal_type
      ),
      '[]'::jsonb
    )
    from public.meal_subscriptions ms
    join public.menu_items m on m.id = ms.menu_item_id
    where ms.user_id = v_uid
  );
end;
$$;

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

  if p_start_date <= current_date then
    perform pg_advisory_xact_lock(hashtext(v_uid::text));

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

  select name into v_name from public.menu_items where id = v_sub.menu_item_id;
  return to_jsonb(v_sub) || jsonb_build_object('menu_items', jsonb_build_object('name', coalesce(v_name, 'Meal')));
end;
$$;

create or replace function public.app_fetch_orders(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);
  return (
    select coalesce(
      jsonb_agg(
        to_jsonb(o) || jsonb_build_object(
          'menu_items', jsonb_build_object('name', m.name, 'is_veg', m.is_veg)
        )
        order by o.order_date desc, o.created_at desc
      ),
      '[]'::jsonb
    )
    from public.orders o
    join public.menu_items m on m.id = o.menu_item_id
    where o.user_id = v_uid
  );
end;
$$;

create or replace function public.app_cancel_order(
  p_token text,
  p_order_id uuid,
  p_reason text default 'Cancelled by student'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_order public.orders%rowtype;
  v_cutoff_hours integer := 2;
  v_slot_time text;
  v_slot_ts timestamptz;
  v_was_debited boolean := false;
  v_mname text;
  v_mveg boolean;
begin
  v_uid := public.session_user_id(p_token);

  select * into v_order from public.orders where id = p_order_id and user_id = v_uid for update;
  if not found then
    raise exception 'Order not found';
  end if;

  if v_order.status not in ('scheduled', 'confirmed') then
    raise exception 'Only scheduled or confirmed orders can be cancelled';
  end if;

  select coalesce((value::text)::integer, 2) into v_cutoff_hours
  from public.settings where key = 'cutoff_hours';

  select coalesce(value ->> v_order.meal_type, '08:00') into v_slot_time
  from public.settings where key = 'slot_timings';

  v_slot_ts := ((v_order.order_date::text || ' ' || coalesce(v_slot_time, '08:00'))::timestamp at time zone 'Asia/Kolkata');

  if now() > (v_slot_ts - make_interval(hours => v_cutoff_hours)) then
    raise exception 'Cancellation cutoff has passed for this meal';
  end if;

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

  select name, is_veg into v_mname, v_mveg from public.menu_items where id = v_order.menu_item_id;
  return to_jsonb(v_order) || jsonb_build_object(
    'menu_items', jsonb_build_object('name', coalesce(v_mname, 'Meal'), 'is_veg', coalesce(v_mveg, true))
  );
end;
$$;

-- 6. Admin Control Center RPCs (Token-authenticated + Admin role check)

create or replace function public.app_admin_fetch_dashboard(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;

  return jsonb_build_object(
    'users', (
      select coalesce(jsonb_agg(u), '[]'::jsonb)
      from (
        select
          p.id, p.name, p.phone, p.email, p.role, p.is_active, p.created_at,
          coalesce(wb.balance, 0)::integer as balance,
          (
            select count(*)::integer from public.meal_subscriptions ms
            where ms.user_id = p.id and ms.status = 'active'
          ) as active_subscriptions,
          exists(
            select 1 from public.admin_allowlist a
            where a.phone = p.phone and a.is_root = true
          ) as is_root_admin
        from public.profiles p
        left join public.wallet_balances wb on wb.user_id = p.id
        order by (case when p.role = 'admin' then 0 when p.role = 'staff' then 1 else 2 end), p.created_at desc
      ) u
    ),
    'allowlist', (
      select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at asc), '[]'::jsonb)
      from public.admin_allowlist a
    ),
    'menu_items', (
      select coalesce(jsonb_agg(to_jsonb(m) order by m.sort_order asc), '[]'::jsonb)
      from public.menu_items m
    ),
    'subscriptions', (
      select coalesce(
        jsonb_agg(
          to_jsonb(s) || jsonb_build_object(
            'menu_items', jsonb_build_object('name', m.name),
            'profiles', jsonb_build_object('name', p.name, 'phone', p.phone)
          )
          order by s.updated_at desc
        ),
        '[]'::jsonb
      )
      from public.meal_subscriptions s
      join public.menu_items m on m.id = s.menu_item_id
      join public.profiles p on p.id = s.user_id
    ),
    'orders', (
      select coalesce(
        jsonb_agg(
          to_jsonb(o) || jsonb_build_object(
            'menu_items', jsonb_build_object('name', m.name, 'is_veg', m.is_veg),
            'profiles', jsonb_build_object('name', p.name, 'phone', p.phone),
            'addresses', case when addr.id is not null then jsonb_build_object('pg_name', addr.pg_name, 'room_no', addr.room_no) else null end
          )
          order by o.order_date desc, o.created_at desc
        ),
        '[]'::jsonb
      )
      from (
        select * from public.orders order by order_date desc, created_at desc limit 150
      ) o
      join public.menu_items m on m.id = o.menu_item_id
      join public.profiles p on p.id = o.user_id
      left join public.addresses addr on addr.id = o.address_id
    ),
    'payments', (
      select coalesce(
        jsonb_agg(
          to_jsonb(pay) || jsonb_build_object(
            'profiles', jsonb_build_object('name', p.name, 'phone', p.phone)
          )
          order by pay.created_at desc
        ),
        '[]'::jsonb
      )
      from (
        select * from public.payments order by created_at desc limit 100
      ) pay
      join public.profiles p on p.id = pay.user_id
    ),
    'settings', (
      select coalesce(jsonb_agg(to_jsonb(st)), '[]'::jsonb) from public.settings st
    )
  );
end;
$$;

create or replace function public.app_admin_save_menu_item(
  p_token text,
  p_id uuid,
  p_name text,
  p_meal_type text,
  p_is_veg boolean,
  p_serving_qty text,
  p_calories integer,
  p_protein_g integer,
  p_carbs_g integer,
  p_fat_g integer,
  p_price integer,
  p_image_url text,
  p_is_available boolean,
  p_sort_order integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_item public.menu_items%rowtype;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;

  if p_id is null then
    insert into public.menu_items (
      name, meal_type, is_veg, serving_qty, calories, protein_g, carbs_g, fat_g, price, image_url, is_available, sort_order
    )
    values (
      trim(p_name), p_meal_type, p_is_veg, trim(p_serving_qty), p_calories, p_protein_g, p_carbs_g, p_fat_g,
      p_price, nullif(trim(coalesce(p_image_url, '')), ''), p_is_available, p_sort_order
    )
    returning * into v_item;
  else
    update public.menu_items
    set name = trim(p_name),
        meal_type = p_meal_type,
        is_veg = p_is_veg,
        serving_qty = trim(p_serving_qty),
        calories = p_calories,
        protein_g = p_protein_g,
        carbs_g = p_carbs_g,
        fat_g = p_fat_g,
        price = p_price,
        image_url = nullif(trim(coalesce(p_image_url, '')), ''),
        is_available = p_is_available,
        sort_order = p_sort_order
    where id = p_id
    returning * into v_item;
  end if;

  return to_jsonb(v_item);
end;
$$;

create or replace function public.app_admin_toggle_menu_availability(
  p_token text,
  p_item_id uuid,
  p_is_available boolean
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  update public.menu_items set is_available = p_is_available where id = p_item_id;
  return true;
end;
$$;

create or replace function public.app_admin_delete_menu_item(
  p_token text,
  p_item_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  delete from public.menu_items where id = p_item_id;
  return true;
end;
$$;

create or replace function public.app_admin_generate_daily_orders(
  p_token text,
  p_target_date date default current_date
)
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  return public.generate_daily_orders_for_date(p_target_date);
end;
$$;

create or replace function public.app_admin_update_order_status(
  p_token text,
  p_order_id uuid,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_order public.orders%rowtype;
  v_was_debited boolean := false;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found';
  end if;

  if p_status = 'cancelled' then
    if v_order.status not in ('scheduled', 'confirmed') then
      raise exception 'Only scheduled or confirmed orders can be cancelled';
    end if;

    select exists(
      select 1 from public.wallet_transactions
      where order_id = v_order.id and type = 'debit'
    ) into v_was_debited;

    update public.orders
    set status = 'cancelled', cancel_reason = 'Cancelled by admin', cancelled_at = now()
    where id = v_order.id;

    if v_was_debited then
      insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
      values (
        v_order.user_id, v_order.total, 'refund', v_order.id,
        format('Admin refund for %s (%s)', v_order.meal_type, to_char(v_order.order_date, 'DD Mon')),
        public.session_user_id(p_token)
      );
    end if;

    return jsonb_build_object('updated', true, 'status', 'cancelled', 'refunded', v_was_debited);
  end if;

  update public.orders
  set status = p_status,
      confirmed_at = case when p_status = 'confirmed' and confirmed_at is null then now() else confirmed_at end,
      delivered_at = case when p_status = 'delivered' then now() else delivered_at end
  where id = p_order_id
  returning * into v_order;

  return jsonb_build_object('updated', true, 'status', v_order.status);
end;
$$;

create or replace function public.app_admin_set_subscription_status(
  p_token text,
  p_subscription_id uuid,
  p_status text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  update public.meal_subscriptions set status = p_status, updated_at = now() where id = p_subscription_id;
  return true;
end;
$$;

create or replace function public.app_admin_adjust_wallet(
  p_token text,
  p_target_user_id uuid,
  p_amount integer,
  p_note text default 'Admin wallet adjustment'
)
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_admin_id uuid;
  v_balance integer;
  v_new_balance integer;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  v_admin_id := public.session_user_id(p_token);

  if p_amount = 0 then
    raise exception 'Adjustment amount cannot be zero';
  end if;

  perform pg_advisory_xact_lock(hashtext(p_target_user_id::text));

  select coalesce(sum(amount), 0)::integer into v_balance
  from public.wallet_transactions where user_id = p_target_user_id;

  v_new_balance := v_balance + p_amount;
  if v_new_balance < 0 then
    raise exception 'Insufficient balance (₹%) for deduction of ₹%', v_balance, abs(p_amount);
  end if;

  insert into public.wallet_transactions (user_id, amount, type, note, created_by)
  values (
    p_target_user_id, p_amount, 'adjustment',
    coalesce(nullif(trim(p_note), ''), 'Admin wallet adjustment'),
    v_admin_id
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

create or replace function public.app_admin_approve_payment(
  p_token text,
  p_payment_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  return public.credit_wallet_from_payment(p_payment_id, 'admin_verified_' || p_payment_id::text);
end;
$$;

create or replace function public.app_admin_set_user_role(
  p_token text,
  p_target_user_id uuid,
  p_role text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_admin_id uuid;
  v_target public.profiles%rowtype;
  v_is_root boolean := false;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  v_admin_id := public.session_user_id(p_token);

  if p_role not in ('customer', 'staff', 'admin') then
    raise exception 'Invalid role';
  end if;

  if p_target_user_id = v_admin_id and p_role <> 'admin' then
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

  update public.profiles set role = p_role where id = p_target_user_id;

  if p_role = 'admin' then
    insert into public.admin_allowlist (phone, note, added_by, is_root)
    values (v_target.phone, 'Promoted via Admin Panel', v_admin_id, false)
    on conflict (phone) do nothing;
  else
    delete from public.admin_allowlist where phone = v_target.phone and is_root = false;
  end if;

  return true;
end;
$$;

create or replace function public.app_admin_toggle_user_active(
  p_token text,
  p_target_user_id uuid,
  p_is_active boolean
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_admin_id uuid;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  v_admin_id := public.session_user_id(p_token);

  if p_target_user_id = v_admin_id and not p_is_active then
    raise exception 'You cannot suspend your own account';
  end if;

  update public.profiles set is_active = p_is_active where id = p_target_user_id;
  return true;
end;
$$;

create or replace function public.app_admin_add_admin_phone(
  p_token text,
  p_phone text,
  p_note text default ''
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_admin_id uuid;
  v_phone text;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  v_admin_id := public.session_user_id(p_token);
  v_phone := public.normalize_indian_phone(p_phone);

  insert into public.admin_allowlist (phone, note, added_by, is_root)
  values (v_phone, coalesce(trim(p_note), ''), v_admin_id, false)
  on conflict (phone) do update
    set note = coalesce(nullif(trim(excluded.note), ''), public.admin_allowlist.note);

  update public.profiles set role = 'admin', is_active = true where phone = v_phone;
  return true;
end;
$$;

create or replace function public.app_admin_remove_admin_phone(
  p_token text,
  p_phone text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_admin_id uuid;
  v_caller_phone text;
  v_phone text;
  v_is_root boolean := false;
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;
  v_admin_id := public.session_user_id(p_token);
  v_phone := public.normalize_indian_phone(p_phone);

  select phone into v_caller_phone from public.profiles where id = v_admin_id;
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

create or replace function public.app_admin_update_settings(
  p_token text,
  p_cutoff_hours integer,
  p_min_topup integer,
  p_max_topup integer,
  p_support_phone text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_session(p_token) then
    raise exception 'Admin access required';
  end if;

  insert into public.settings (key, value, updated_at)
  values
    ('cutoff_hours', to_jsonb(p_cutoff_hours), now()),
    ('topup_limits', jsonb_build_object('min', p_min_topup, 'max', p_max_topup), now()),
    ('support_phone', to_jsonb(trim(p_support_phone)), now())
  on conflict (key) do update
    set value = excluded.value,
        updated_at = now();

  return true;
end;
$$;

grant execute on function public.mobile_sign_up(text, text) to anon, authenticated;
grant execute on function public.mobile_sign_in(text, text) to anon, authenticated;
grant execute on function public.mobile_restore_session(text) to anon, authenticated;
grant execute on function public.mobile_sign_out(text) to anon, authenticated;
grant execute on function public.mobile_complete_registration(text, text, text, text, text, text, text, text, text, double precision, double precision) to anon, authenticated;
grant execute on function public.mobile_save_address(text, uuid, text, text, text, text, text, text, text, double precision, double precision, boolean) to anon, authenticated;
grant execute on function public.mobile_set_default_address(text, uuid) to anon, authenticated;
grant execute on function public.app_fetch_wallet_summary(text) to anon, authenticated;
grant execute on function public.app_fetch_transactions(text) to anon, authenticated;
grant execute on function public.app_fetch_payments(text) to anon, authenticated;
grant execute on function public.app_create_recharge_request(text, integer, text) to anon, authenticated;
grant execute on function public.app_fetch_notifications(text) to anon, authenticated;
grant execute on function public.app_mark_notifications_read(text) to anon, authenticated;
grant execute on function public.app_fetch_subscriptions(text) to anon, authenticated;
grant execute on function public.app_activate_subscription(text, uuid, date, date) to anon, authenticated;
grant execute on function public.app_set_subscription_status(text, uuid, text) to anon, authenticated;
grant execute on function public.app_fetch_orders(text) to anon, authenticated;
grant execute on function public.app_cancel_order(text, uuid, text) to anon, authenticated;
grant execute on function public.app_admin_fetch_dashboard(text) to anon, authenticated;
grant execute on function public.app_admin_save_menu_item(text, uuid, text, text, boolean, text, integer, integer, integer, integer, integer, text, boolean, integer) to anon, authenticated;
grant execute on function public.app_admin_toggle_menu_availability(text, uuid, boolean) to anon, authenticated;
grant execute on function public.app_admin_delete_menu_item(text, uuid) to anon, authenticated;
grant execute on function public.app_admin_generate_daily_orders(text, date) to anon, authenticated;
grant execute on function public.app_admin_update_order_status(text, uuid, text) to anon, authenticated;
grant execute on function public.app_admin_set_subscription_status(text, uuid, text) to anon, authenticated;
grant execute on function public.app_admin_adjust_wallet(text, uuid, integer, text) to anon, authenticated;
grant execute on function public.app_admin_approve_payment(text, uuid) to anon, authenticated;
grant execute on function public.app_admin_set_user_role(text, uuid, text) to anon, authenticated;
grant execute on function public.app_admin_toggle_user_active(text, uuid, boolean) to anon, authenticated;
grant execute on function public.app_admin_add_admin_phone(text, text, text) to anon, authenticated;
grant execute on function public.app_admin_remove_admin_phone(text, text) to anon, authenticated;
grant execute on function public.app_admin_update_settings(text, integer, integer, integer, text) to anon, authenticated;

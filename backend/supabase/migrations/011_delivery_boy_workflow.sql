-- PG Food App - Phase 11 Migration:
-- 1. Support 'dispatched' status + dispatched_at timestamp on orders
-- 2. Allow delivery partner number '123456789' (+91123456789) in normalize_indian_phone
-- 3. Seed delivery partner account (123456789 / delivery, role='staff')
-- 4. Add app_delivery_orders RPC for upcoming & today's deliveries

create extension if not exists "pgcrypto";

-- 1. Add dispatched_at column & extend orders status check constraint
alter table public.orders
  add column if not exists dispatched_at timestamptz;

do $$
declare
  v_constraint text;
begin
  select conname into v_constraint
  from pg_constraint
  where conrelid = 'public.orders'::regclass
    and contype = 'c'
    and pg_get_constraintdef(oid) ilike '%scheduled%confirmed%delivered%';

  if v_constraint is not null then
    execute format('alter table public.orders drop constraint %I', v_constraint);
  end if;
end $$;

alter table public.orders
  drop constraint if exists orders_status_check;

alter table public.orders
  add constraint orders_status_check
  check (status in ('scheduled', 'confirmed', 'dispatched', 'delivered', 'cancelled', 'failed'));

-- 2. Support 9-digit delivery partner number (123456789) alongside 10-digit Indian numbers
create or replace function public.normalize_indian_phone(p_phone text)
returns text
language plpgsql
immutable
as $$
declare
  v_digits text;
begin
  v_digits := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_digits = '123456789' or v_digits = '91123456789' then
    return '+91123456789';
  end if;
  if length(v_digits) = 10 and v_digits ~ '^[6-9]\d{9}$' then
    return '+91' || v_digits;
  end if;
  if length(v_digits) = 12 and v_digits ~ '^91[6-9]\d{9}$' then
    return '+' || v_digits;
  end if;
  raise exception 'Enter a valid 10-digit Indian mobile number';
end;
$$;

-- 3. Seed delivery partner account: phone 123456789 (+91123456789), password 'delivery', role 'staff'
do $$
declare
  v_uid uuid;
  v_client_digest text;
  v_salt text;
  v_hash text;
begin
  v_client_digest := encode(digest('pgfood_v1|+91123456789|delivery', 'sha256'), 'hex');
  v_salt := encode(gen_random_bytes(16), 'hex');
  v_hash := encode(digest(v_salt || ':' || v_client_digest, 'sha256'), 'hex');

  select id into v_uid from public.profiles where phone = '+91123456789' limit 1;

  if v_uid is null then
    insert into public.profiles (name, phone, email, role, is_active)
    values ('Delivery Partner', '+91123456789', '', 'staff', true)
    returning id into v_uid;
  else
    update public.profiles
    set role = 'staff',
        is_active = true,
        name = case when name in ('', 'New Student') then 'Delivery Partner' else name end
    where id = v_uid;
  end if;

  insert into public.app_credentials (user_id, phone, password_salt, password_hash, hash_algo)
  values (v_uid, '+91123456789', v_salt, v_hash, 'sha256')
  on conflict (phone) do update
    set user_id = excluded.user_id,
        password_salt = excluded.password_salt,
        password_hash = excluded.password_hash,
        hash_algo = 'sha256';
end $$;

-- 4. Delivery staff / Admin order list (upcoming & up-to-date deliveries)
create or replace function public.app_delivery_orders(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_or_staff_session(p_token) then
    raise exception 'Delivery staff or admin access required';
  end if;

  return coalesce((
    select jsonb_agg(row_to_json(o_row) order by o_row.order_date asc, o_row.meal_rank asc, o_row.created_at desc)
    from (
      select
        o.*,
        case o.meal_type when 'breakfast' then 1 when 'lunch' then 2 else 3 end as meal_rank,
        jsonb_build_object('name', m.name, 'is_veg', m.is_veg) as menu_items,
        jsonb_build_object('name', p.name, 'phone', p.phone) as profiles,
        case when a.id is not null
          then jsonb_build_object('pg_name', a.pg_name, 'room_no', a.room_no)
          else null
        end as addresses
      from public.orders o
      join public.menu_items m on m.id = o.menu_item_id
      join public.profiles p on p.id = o.user_id
      left join public.addresses a on a.id = o.address_id
      where o.order_date >= (current_date - 1)
    ) o_row
  ), '[]'::jsonb);
end;
$$;

-- 5. Update app_admin_update_order_status to record dispatched_at & notify on dispatch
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
  v_actor_id uuid;
  v_order public.orders%rowtype;
  v_item_name text;
  v_was_debited boolean := false;
  v_balance integer;
  v_daily_burn integer;
begin
  if not public.is_admin_or_staff_session(p_token) then
    raise exception 'Admin or delivery staff access required';
  end if;

  v_actor_id := public.session_user_id(p_token);

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found';
  end if;

  if p_status = 'cancelled' then
    if v_order.status not in ('scheduled', 'confirmed', 'dispatched') then
      raise exception 'Only scheduled, confirmed, or dispatched orders can be cancelled';
    end if;

    select exists(
      select 1 from public.wallet_transactions
      where order_id = v_order.id and type = 'debit'
    ) into v_was_debited;

    update public.orders
    set status = 'cancelled',
        cancel_reason = 'Not delivered / cancelled by staff',
        cancelled_at = now()
    where id = v_order.id;

    if v_was_debited then
      insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
      values (
        v_order.user_id, v_order.total, 'refund', v_order.id,
        format('Refund for %s (%s)', v_order.meal_type, to_char(v_order.order_date, 'DD Mon')),
        v_actor_id
      );
    end if;

    return jsonb_build_object('updated', true, 'status', 'cancelled', 'refunded', v_was_debited);
  end if;

  if p_status = 'dispatched' then
    if v_order.status in ('cancelled', 'delivered') then
      raise exception 'Cannot dispatch a cancelled or delivered order';
    end if;

    select name into v_item_name from public.menu_items where id = v_order.menu_item_id;

    update public.orders
    set status = 'dispatched',
        confirmed_at = coalesce(confirmed_at, now()),
        dispatched_at = coalesce(dispatched_at, now())
    where id = v_order.id
    returning * into v_order;

    insert into public.notifications (user_id, type, title, body)
    values (
      v_order.user_id,
      'daily_deduction',
      format('%s Dispatched', initcap(v_order.meal_type)),
      format('%s (%s) is out for delivery.', coalesce(v_item_name, v_order.meal_type), to_char(v_order.order_date, 'DD Mon'))
    );

    return jsonb_build_object('updated', true, 'status', v_order.status, 'dispatched_at', v_order.dispatched_at);
  end if;

  if p_status = 'delivered' then
    if v_order.status = 'cancelled' then
      raise exception 'Cancelled orders cannot be marked delivered';
    end if;

    perform pg_advisory_xact_lock(hashtext(v_order.user_id::text));

    select exists(
      select 1 from public.wallet_transactions
      where order_id = v_order.id and type = 'debit'
    ) into v_was_debited;

    if not v_was_debited then
      select coalesce(sum(amount), 0)::integer into v_balance
      from public.wallet_transactions
      where user_id = v_order.user_id;

      if v_balance < v_order.total then
        raise exception 'Insufficient wallet balance (₹%) to mark ₹% order as delivered', v_balance, v_order.total;
      end if;

      select name into v_item_name from public.menu_items where id = v_order.menu_item_id;

      insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
      values (
        v_order.user_id,
        -v_order.total,
        'debit',
        v_order.id,
        format('%s delivered (%s)', initcap(v_order.meal_type), coalesce(v_item_name, 'Meal')),
        v_actor_id
      );

      v_balance := v_balance - v_order.total;

      insert into public.notifications (user_id, type, title, body)
      values (
        v_order.user_id,
        'daily_deduction',
        format('%s Delivered', initcap(v_order.meal_type)),
        format('₹%s deducted for %s (%s). Remaining balance: ₹%s.',
          v_order.total, coalesce(v_item_name, v_order.meal_type), to_char(v_order.order_date, 'DD Mon'), v_balance)
      );

      select coalesce(sum(daily_price), 0)::integer into v_daily_burn
      from public.meal_subscriptions where user_id = v_order.user_id and status = 'active';

      if v_daily_burn > 0 and v_balance < v_daily_burn then
        insert into public.notifications (user_id, type, title, body)
        values (
          v_order.user_id,
          'low_balance',
          'Low Wallet Balance',
          format('Balance ₹%s is below your daily meal total (₹%s).', v_balance, v_daily_burn)
        );
      end if;
    end if;
  end if;

  update public.orders
  set status = p_status,
      confirmed_at = case when p_status in ('confirmed', 'dispatched', 'delivered') and confirmed_at is null then now() else confirmed_at end,
      dispatched_at = case when p_status = 'delivered' and dispatched_at is null then now() else dispatched_at end,
      delivered_at = case when p_status = 'delivered' then coalesce(delivered_at, now()) else delivered_at end
  where id = v_order.id
  returning * into v_order;

  return jsonb_build_object('updated', true, 'status', v_order.status, 'delivered_at', v_order.delivered_at);
end;
$$;

grant execute on function public.app_delivery_orders(text) to anon, authenticated;
grant execute on function public.app_admin_update_order_status(text, uuid, text) to anon, authenticated;

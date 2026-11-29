-- PG Food App - Phase 10 Migration:
-- Deduct wallet money ONLY when Admin or Delivery Boy (staff) marks an order as 'delivered'.
-- Confirming / generating daily orders checks balance & sets status='confirmed', without debiting yet.

create or replace function public.is_admin_or_staff_session(p_token text)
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
    where id = v_uid
      and role in ('admin', 'staff')
      and is_active = true
  );
end;
$$;

-- 1. Activate subscription: confirm today's order if balance is enough, NO debit until delivered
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

        insert into public.notifications (user_id, type, title, body)
        values (
          v_uid, 'daily_deduction', format('%s Confirmed', initcap(v_sub.meal_type)),
          format('%s (%s) confirmed. ₹%s will be deducted when delivered.',
            v_item.name, to_char(p_start_date, 'DD Mon'), v_order.total)
        );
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

-- 2. Daily order generation: confirms orders if balance is sufficient, NO debit until delivered
create or replace function public.generate_daily_orders_for_date(p_target_date date default current_date)
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sub record;
  v_order public.orders%rowtype;
  v_balance integer;
  v_address_id uuid;
  v_processed integer := 0;
begin
  for v_sub in
    select s.*, m.name as item_name, m.price as current_item_price, m.is_available
    from public.meal_subscriptions s
    join public.menu_items m on m.id = s.menu_item_id
    where s.status = 'active'
      and s.start_date <= p_target_date
      and (s.end_date is null or s.end_date >= p_target_date)
  loop
    perform pg_advisory_xact_lock(hashtext(v_sub.user_id::text));

    select id into v_address_id
    from public.addresses
    where user_id = v_sub.user_id
    order by is_default desc, created_at asc
    limit 1;

    insert into public.orders (
      user_id, subscription_id, address_id, menu_item_id, meal_type,
      quantity, unit_price, total, order_date, status
    )
    values (
      v_sub.user_id, v_sub.id, v_address_id, v_sub.menu_item_id, v_sub.meal_type,
      1, v_sub.daily_price, v_sub.daily_price, p_target_date, 'scheduled'
    )
    on conflict (user_id, meal_type, order_date) do nothing;

    select * into v_order
    from public.orders
    where user_id = v_sub.user_id
      and meal_type = v_sub.meal_type
      and order_date = p_target_date
    for update;

    if v_order.status = 'scheduled' then
      select coalesce(sum(amount), 0)::integer into v_balance
      from public.wallet_transactions
      where user_id = v_sub.user_id;

      if v_balance >= v_order.total then
        update public.orders
        set status = 'confirmed',
            confirmed_at = now(),
            failure_reason = null
        where id = v_order.id;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_sub.user_id,
          'daily_deduction',
          format('%s Confirmed', initcap(v_sub.meal_type)),
          format('%s (%s) confirmed. ₹%s will be deducted on delivery.',
            v_sub.item_name, to_char(p_target_date, 'DD Mon'), v_order.total)
        );
      else
        update public.orders
        set status = 'failed',
            failure_reason = 'Insufficient wallet balance'
        where id = v_order.id;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_sub.user_id,
          'insufficient_balance',
          format('%s Order Skipped', initcap(v_sub.meal_type)),
          format('Insufficient balance (₹%s) for ₹%s %s. Recharge wallet to resume future meals.',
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

-- 3. Admin / Delivery Boy marks order status: DEBIT happens here when p_status = 'delivered'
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
        v_actor_id
      );
    end if;

    return jsonb_build_object('updated', true, 'status', 'cancelled', 'refunded', v_was_debited);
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
      confirmed_at = case when p_status in ('confirmed', 'delivered') and confirmed_at is null then now() else confirmed_at end,
      delivered_at = case when p_status = 'delivered' then coalesce(delivered_at, now()) else delivered_at end
  where id = v_order.id
  returning * into v_order;

  return jsonb_build_object('updated', true, 'status', v_order.status);
end;
$$;

grant execute on function public.is_admin_or_staff_session(text) to anon, authenticated;
grant execute on function public.app_admin_update_order_status(text, uuid, text) to anon, authenticated;

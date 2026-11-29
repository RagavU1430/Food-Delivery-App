-- PG Food App - Phase 2 Migration:
-- Flexible Prepaid Wallet, Independent Meal Subscriptions, Daily Orders,
-- Atomic Ledger Transactions, Notifications, and Row Level Security.

-- 1. Update/seed settings for flexible recharge & daily order generation
insert into public.settings (key, value)
values
  ('topup_limits', '{"min": 50, "max": 10000}'::jsonb),
  ('cutoff_hours', '2'::jsonb),
  ('slot_timings', '{"breakfast": "08:00", "lunch": "13:00", "dinner": "20:00"}'::jsonb),
  ('order_generation_time', '"05:30"'::jsonb)
on conflict (key) do update set value = excluded.value, updated_at = now();

-- 2. Payments table (one row per recharge attempt; never trust frontend alone)
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  razorpay_order_id text not null unique,
  razorpay_payment_id text unique,
  amount integer not null check (amount > 0),
  payment_method text not null default 'upi' check (payment_method in ('upi', 'card', 'netbanking')),
  status text not null default 'created' check (status in ('created', 'paid', 'failed')),
  failure_reason text,
  verified_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_payments_user_created on public.payments(user_id, created_at desc);

-- 3. Meal subscriptions (independent per user & meal_type: breakfast/lunch/dinner)
create table if not exists public.meal_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  meal_type text not null check (meal_type in ('breakfast', 'lunch', 'dinner')),
  menu_item_id uuid not null references public.menu_items(id),
  daily_price integer not null check (daily_price > 0),
  status text not null default 'active' check (status in ('active', 'paused', 'cancelled')),
  start_date date not null default current_date,
  end_date date,
  last_generated_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_subscription_user_meal unique (user_id, meal_type),
  constraint chk_subscription_dates check (end_date is null or end_date >= start_date)
);

create index if not exists idx_subscriptions_active on public.meal_subscriptions(status, meal_type);

-- 4. Daily orders (one per user + meal_type + order_date)
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  subscription_id uuid references public.meal_subscriptions(id) on delete set null,
  address_id uuid references public.addresses(id) on delete set null,
  menu_item_id uuid not null references public.menu_items(id),
  meal_type text not null check (meal_type in ('breakfast', 'lunch', 'dinner')),
  quantity integer not null default 1 check (quantity > 0),
  unit_price integer not null check (unit_price > 0),
  total integer not null check (total > 0),
  order_date date not null,
  status text not null default 'scheduled'
    check (status in ('scheduled', 'confirmed', 'delivered', 'cancelled', 'failed')),
  cancel_reason text,
  failure_reason text,
  confirmed_at timestamptz,
  cancelled_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  constraint uq_order_user_meal_date unique (user_id, meal_type, order_date)
);

create index if not exists idx_orders_user_date on public.orders(user_id, order_date desc);
create index if not exists idx_orders_status_date on public.orders(order_date, meal_type, status);

-- 5. Wallet transactions ledger (append-only; credits positive, debits negative)
create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  amount integer not null check (amount <> 0),
  type text not null check (type in ('topup', 'debit', 'refund', 'adjustment')),
  order_id uuid references public.orders(id) on delete restrict,
  payment_id uuid references public.payments(id) on delete restrict,
  note text not null default '',
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create index if not exists idx_wallet_tx_user_created on public.wallet_transactions(user_id, created_at desc);

-- Prevent duplicate top-up credits and duplicate order debits
create unique index if not exists uq_wallet_topup_payment
  on public.wallet_transactions(payment_id)
  where type = 'topup' and payment_id is not null;

create unique index if not exists uq_wallet_debit_order
  on public.wallet_transactions(order_id)
  where type = 'debit' and order_id is not null;

-- 6. User notifications
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (
    type in (
      'recharge_success',
      'payment_failed',
      'order_confirmed',
      'daily_deduction',
      'low_balance',
      'insufficient_balance',
      'order_cancelled'
    )
  ),
  title text not null,
  body text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_notifications_user_created on public.notifications(user_id, created_at desc);

-- 7. Derived wallet balance view (never edited directly)
create or replace view public.wallet_balances
with (security_invoker = true) as
select
  p.id as user_id,
  coalesce(sum(wt.amount), 0)::integer as balance
from public.profiles p
left join public.wallet_transactions wt on wt.user_id = p.id
group by p.id;

-- 8. Row Level Security
alter table public.payments enable row level security;
alter table public.meal_subscriptions enable row level security;
alter table public.orders enable row level security;
alter table public.wallet_transactions enable row level security;
alter table public.notifications enable row level security;

create policy "Users can view own payments"
  on public.payments for select
  using (auth.uid() = user_id or public.is_admin());

create policy "Users can view own subscriptions"
  on public.meal_subscriptions for select
  using (auth.uid() = user_id or public.is_admin());

create policy "Users can manage own subscriptions"
  on public.meal_subscriptions for insert
  with check (auth.uid() = user_id);

create policy "Users can update own subscriptions"
  on public.meal_subscriptions for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users can view own orders"
  on public.orders for select
  using (auth.uid() = user_id or public.is_admin());

create policy "Users can view own wallet transactions"
  on public.wallet_transactions for select
  using (auth.uid() = user_id or public.is_admin());

create policy "Users can view own notifications"
  on public.notifications for select
  using (auth.uid() = user_id);

create policy "Users can mark own notifications read"
  on public.notifications for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 9. Transaction-safe backend RPC functions

-- A) Credit wallet from verified payment (idempotent)
create or replace function public.credit_wallet_from_payment(
  p_payment_id uuid,
  p_razorpay_payment_id text
)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_payment public.payments%rowtype;
  v_new_balance integer;
begin
  select * into v_payment
  from public.payments
  where id = p_payment_id
  for update;

  if not found then
    raise exception 'Payment record not found';
  end if;

  if v_payment.status = 'paid' then
    select coalesce(sum(amount), 0)::integer into v_new_balance
    from public.wallet_transactions
    where user_id = v_payment.user_id;
    return jsonb_build_object('already_processed', true, 'balance', v_new_balance);
  end if;

  update public.payments
  set status = 'paid',
      razorpay_payment_id = p_razorpay_payment_id,
      verified_at = now()
  where id = p_payment_id;

  insert into public.wallet_transactions (user_id, amount, type, payment_id, note, created_by)
  values (
    v_payment.user_id,
    v_payment.amount,
    'topup',
    v_payment.id,
    format('Wallet recharge (%s)', upper(v_payment.payment_method)),
    v_payment.user_id
  )
  on conflict do nothing;

  select coalesce(sum(amount), 0)::integer into v_new_balance
  from public.wallet_transactions
  where user_id = v_payment.user_id;

  insert into public.notifications (user_id, type, title, body)
  values (
    v_payment.user_id,
    'recharge_success',
    'Wallet Recharged',
    format('₹%s added to your wallet. New balance: ₹%s.', v_payment.amount, v_new_balance)
  );

  return jsonb_build_object('already_processed', false, 'balance', v_new_balance);
end;
$$;

-- B) Generate & confirm daily orders for active subscriptions (no negative balances)
create or replace function public.generate_daily_orders_for_date(p_target_date date default current_date)
returns integer
language plpgsql
security definer
as $$
declare
  v_sub record;
  v_order public.orders%rowtype;
  v_balance integer;
  v_daily_burn integer;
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
    -- Serialize wallet operations per user to prevent race conditions
    perform pg_advisory_xact_lock(hashtext(v_sub.user_id::text));

    select id into v_address_id
    from public.addresses
    where user_id = v_sub.user_id
    order by is_default desc, created_at asc
    limit 1;

    -- Insert scheduled order if none exists yet for (user, meal_type, date)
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

    -- Only confirm & debit if order is currently scheduled (skip cancelled/confirmed/delivered)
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

        insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
        values (
          v_sub.user_id,
          -v_order.total,
          'debit',
          v_order.id,
          format('%s subscription (%s)', initcap(v_sub.meal_type), v_sub.item_name),
          v_sub.user_id
        );

        v_balance := v_balance - v_order.total;

        insert into public.notifications (user_id, type, title, body)
        values (
          v_sub.user_id,
          'daily_deduction',
          format('%s Confirmed', initcap(v_sub.meal_type)),
          format('₹%s deducted for %s (%s). Remaining balance: ₹%s.',
            v_order.total, v_sub.item_name, to_char(p_target_date, 'DD Mon'), v_balance)
        );

        select coalesce(sum(daily_price), 0)::integer into v_daily_burn
        from public.meal_subscriptions
        where user_id = v_sub.user_id and status = 'active';

        if v_daily_burn > 0 and v_balance < v_daily_burn then
          insert into public.notifications (user_id, type, title, body)
          values (
            v_sub.user_id,
            'low_balance',
            'Low Wallet Balance',
            format('Balance ₹%s is below your daily meal total (₹%s). Recharge to avoid skipped meals.',
              v_balance, v_daily_burn)
          );
        end if;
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

-- C) Cancel a single meal order before cutoff (refunds only if already debited)
create or replace function public.cancel_meal_order(
  p_order_id uuid,
  p_reason text default 'Cancelled by student'
)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_order public.orders%rowtype;
  v_cutoff_hours integer := 2;
  v_slot_time text;
  v_slot_ts timestamptz;
  v_was_debited boolean := false;
begin
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found';
  end if;

  if auth.uid() is not null and v_order.user_id <> auth.uid() and not public.is_admin() then
    raise exception 'Not authorized to cancel this order';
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
  where id = v_order.id;

  if v_was_debited then
    insert into public.wallet_transactions (user_id, amount, type, order_id, note, created_by)
    values (
      v_order.user_id,
      v_order.total,
      'refund',
      v_order.id,
      format('Refund for cancelled %s (%s)', v_order.meal_type, to_char(v_order.order_date, 'DD Mon')),
      v_order.user_id
    );
  end if;

  insert into public.notifications (user_id, type, title, body)
  values (
    v_order.user_id,
    'order_cancelled',
    format('%s Cancelled', initcap(v_order.meal_type)),
    case when v_was_debited then
      format('Cancelled %s for %s. ₹%s refunded to your wallet.', v_order.meal_type, to_char(v_order.order_date, 'DD Mon'), v_order.total)
    else
      format('Cancelled %s for %s. No wallet deduction made.', v_order.meal_type, to_char(v_order.order_date, 'DD Mon'))
    end
  );

  return jsonb_build_object('cancelled', true, 'refunded', v_was_debited);
end;
$$;

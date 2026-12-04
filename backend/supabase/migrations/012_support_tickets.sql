-- PG Food App - Phase 12 Migration:
-- 1. Allow 'support_ticket' notification type
-- 2. Create support_tickets table (unbounded message text for any length)
-- 3. Notify all active admins & staff immediately when a ticket is raised
-- 4. Allow both admin and staff to view, reply to, and resolve tickets

-- 1. Extend notifications.type check constraint
do $$
declare
  v_constraint text;
begin
  select conname into v_constraint
  from pg_constraint
  where conrelid = 'public.notifications'::regclass
    and contype = 'c'
    and pg_get_constraintdef(oid) ilike '%recharge_success%';

  if v_constraint is not null then
    execute format('alter table public.notifications drop constraint %I', v_constraint);
  end if;
end $$;

alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (
    type in (
      'recharge_success',
      'payment_failed',
      'order_confirmed',
      'daily_deduction',
      'low_balance',
      'insufficient_balance',
      'order_cancelled',
      'support_ticket'
    )
  );

-- 2. Support tickets table (message is unbounded text -> any length)
create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_code text not null unique,
  user_id uuid not null references public.profiles(id) on delete cascade,
  category text not null,
  message text not null,
  status text not null default 'open' check (status in ('open', 'in_progress', 'resolved')),
  staff_reply text not null default '',
  handled_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  resolved_at timestamptz
);

create index if not exists idx_support_tickets_user_created
  on public.support_tickets(user_id, created_at desc);

create index if not exists idx_support_tickets_status_created
  on public.support_tickets(status, created_at desc);

alter table public.support_tickets enable row level security;

-- 3. Student creates support ticket -> immediately notifies all active admins & staff
create or replace function public.app_create_support_ticket(
  p_token text,
  p_category text,
  p_message text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_category text := coalesce(nullif(trim(p_category), ''), 'Other');
  v_message text := trim(coalesce(p_message, ''));
  v_code text;
  v_ticket public.support_tickets%rowtype;
  v_user_name text;
  v_user_phone text;
  v_preview text;
begin
  v_uid := public.session_user_id(p_token);

  if length(v_message) = 0 then
    raise exception 'Please describe your issue before submitting.';
  end if;

  select name, phone into v_user_name, v_user_phone
  from public.profiles
  where id = v_uid;

  v_code := 'PG-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  insert into public.support_tickets (
    ticket_code, user_id, category, message, status
  )
  values (
    v_code, v_uid, v_category, v_message, 'open'
  )
  returning * into v_ticket;

  v_preview := case
    when length(v_message) > 140 then left(v_message, 140) || '...'
    else v_message
  end;

  insert into public.notifications (user_id, type, title, body)
  select
    p.id,
    'support_ticket',
    'New Ticket ' || v_code || ' (' || v_category || ')',
    coalesce(nullif(v_user_name, ''), 'Student') ||
      case when coalesce(v_user_phone, '') <> '' then ' (' || v_user_phone || ')' else '' end ||
      ': ' || v_preview
  from public.profiles p
  where p.role in ('admin', 'staff')
    and p.is_active = true;

  return to_jsonb(v_ticket) || jsonb_build_object(
    'user_name', coalesce(v_user_name, 'Student'),
    'user_phone', coalesce(v_user_phone, ''),
    'handler_name', ''
  );
end;
$$;

-- 4. Student fetches their own support tickets
create or replace function public.app_fetch_my_support_tickets(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := public.session_user_id(p_token);

  return coalesce((
    select jsonb_agg(
      to_jsonb(t) || jsonb_build_object(
        'user_name', coalesce(u.name, 'Student'),
        'user_phone', coalesce(u.phone, ''),
        'handler_name', coalesce(h.name, '')
      )
      order by t.created_at desc
    )
    from public.support_tickets t
    left join public.profiles u on u.id = t.user_id
    left join public.profiles h on h.id = t.handled_by
    where t.user_id = v_uid
  ), '[]'::jsonb);
end;
$$;

-- 5. Admin or Staff fetches all support tickets
create or replace function public.app_staff_fetch_support_tickets(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin_or_staff_session(p_token) then
    raise exception 'Admin or staff access required';
  end if;

  return coalesce((
    select jsonb_agg(
      to_jsonb(t) || jsonb_build_object(
        'user_name', coalesce(u.name, 'Student'),
        'user_phone', coalesce(u.phone, ''),
        'handler_name', coalesce(h.name, '')
      )
      order by
        case t.status
          when 'open' then 0
          when 'in_progress' then 1
          else 2
        end,
        t.created_at desc
    )
    from public.support_tickets t
    left join public.profiles u on u.id = t.user_id
    left join public.profiles h on h.id = t.handled_by
  ), '[]'::jsonb);
end;
$$;

-- 6. Admin or Staff updates status / replies to a ticket -> notifies customer
create or replace function public.app_staff_update_support_ticket(
  p_token text,
  p_ticket_id uuid,
  p_status text,
  p_staff_reply text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_staff_id uuid;
  v_ticket public.support_tickets%rowtype;
  v_reply text := trim(coalesce(p_staff_reply, ''));
  v_user_name text;
  v_user_phone text;
  v_handler_name text;
begin
  if not public.is_admin_or_staff_session(p_token) then
    raise exception 'Admin or staff access required';
  end if;

  if p_status not in ('open', 'in_progress', 'resolved') then
    raise exception 'Invalid ticket status: %', p_status;
  end if;

  v_staff_id := public.session_user_id(p_token);

  update public.support_tickets
  set status = p_status,
      staff_reply = case when length(v_reply) > 0 then v_reply else staff_reply end,
      handled_by = v_staff_id,
      updated_at = now(),
      resolved_at = case when p_status = 'resolved' then coalesce(resolved_at, now()) else null end
  where id = p_ticket_id
  returning * into v_ticket;

  if not found then
    raise exception 'Support ticket not found.';
  end if;

  select name, phone into v_user_name, v_user_phone from public.profiles where id = v_ticket.user_id;
  select name into v_handler_name from public.profiles where id = v_staff_id;

  insert into public.notifications (user_id, type, title, body)
  values (
    v_ticket.user_id,
    'support_ticket',
    'Ticket ' || v_ticket.ticket_code || ' ' ||
      case p_status
        when 'resolved' then 'Resolved'
        when 'in_progress' then 'In Progress'
        else 'Updated'
      end,
    case
      when length(v_ticket.staff_reply) > 0 then v_ticket.staff_reply
      else 'Your support ticket status is now ' || replace(p_status, '_', ' ') || '.'
    end
  );

  return to_jsonb(v_ticket) || jsonb_build_object(
    'user_name', coalesce(v_user_name, 'Student'),
    'user_phone', coalesce(v_user_phone, ''),
    'handler_name', coalesce(v_handler_name, '')
  );
end;
$$;

grant execute on function public.app_create_support_ticket(text, text, text) to anon, authenticated;
grant execute on function public.app_fetch_my_support_tickets(text) to anon, authenticated;
grant execute on function public.app_staff_fetch_support_tickets(text) to anon, authenticated;
grant execute on function public.app_staff_update_support_ticket(text, uuid, text, text) to anon, authenticated;

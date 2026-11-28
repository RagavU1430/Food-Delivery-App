-- PG Food App - Phase 1 Schema (profiles, addresses, menu_items, settings)

create extension if not exists "pgcrypto";

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 2 and 50),
  phone text not null unique,
  email text not null,
  role text not null default 'customer' check (role in ('customer', 'admin', 'staff')),
  fcm_token text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  label text not null default 'PG' check (label in ('Home', 'PG', 'Other')),
  pg_name text not null,
  room_no text not null,
  street text not null,
  area text not null,
  landmark text,
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  lat double precision,
  lng double precision,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_addresses_user_id on public.addresses(user_id);

create table if not exists public.menu_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  meal_type text not null check (meal_type in ('breakfast', 'lunch', 'dinner')),
  is_veg boolean not null default true,
  serving_qty text not null,
  calories integer not null check (calories >= 0),
  protein_g integer not null check (protein_g >= 0),
  price integer not null check (price > 0),
  image_url text,
  is_available boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists idx_menu_items_meal_type on public.menu_items(meal_type, sort_order);

create table if not exists public.settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and is_active = true
  );
$$;

alter table public.profiles enable row level security;
alter table public.addresses enable row level security;
alter table public.menu_items enable row level security;
alter table public.settings enable row level security;

create policy "Users can view own profile"
  on public.profiles for select
  using (auth.uid() = id or public.is_admin());

create policy "Users can insert own customer profile"
  on public.profiles for insert
  with check (auth.uid() = id and role = 'customer');

create policy "Users can update own profile fields"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id and role = 'customer');

create policy "Users can view own addresses"
  on public.addresses for select
  using (auth.uid() = user_id or public.is_admin());

create policy "Users can insert own addresses"
  on public.addresses for insert
  with check (auth.uid() = user_id);

create policy "Users can update own addresses"
  on public.addresses for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users can delete own addresses"
  on public.addresses for delete
  using (auth.uid() = user_id);

create policy "Authenticated users can read menu items"
  on public.menu_items for select
  using (auth.role() = 'authenticated');

create policy "Admins can manage menu items"
  on public.menu_items for all
  using (public.is_admin())
  with check (public.is_admin());

create policy "Authenticated users can read settings"
  on public.settings for select
  using (auth.role() = 'authenticated');

create policy "Admins can manage settings"
  on public.settings for all
  using (public.is_admin())
  with check (public.is_admin());


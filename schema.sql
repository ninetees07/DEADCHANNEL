-- =====================================================
-- Supabase schema: profiles (name, username, city)
-- Run this in Supabase Dashboard -> SQL Editor
-- Safe to run more than once.
-- =====================================================

-- 1. Profiles table (linked to auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  username text unique,
  city text,
  created_at timestamptz default now()
);

-- 2. Username rules: 3-20 chars, letters/numbers/underscore only
alter table public.profiles
  drop constraint if exists username_format;

alter table public.profiles
  add constraint username_format
  check (username ~ '^[a-zA-Z0-9_]{3,20}$');

-- 3. Row Level Security
alter table public.profiles enable row level security;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
  on public.profiles for select
  using (auth.uid() = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update
  using (auth.uid() = id);

-- 4. Auto-create a profile when a user signs up
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, username, city)
  values (
    new.id,
    new.raw_user_meta_data->>'full_name',
    lower(new.raw_user_meta_data->>'username'),
    new.raw_user_meta_data->>'city'
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 5. Check if a username is free (callable from the frontend)
create or replace function public.is_username_available(u text)
returns boolean
language sql
security definer set search_path = ''
as $$
  select not exists (
    select 1 from public.profiles where username = lower(u)
  );
$$;

grant execute on function public.is_username_available(text) to anon, authenticated;

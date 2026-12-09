-- Run once in Supabase: SQL Editor > New query > Run
create table public.schools (id uuid primary key default gen_random_uuid(), name text not null);
create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  school_id uuid not null references public.schools,
  role text not null default 'teacher' check (role in ('admin','teacher','hr')),
  full_name text);
create table public.school_data (
  school_id uuid references public.schools on delete cascade,
  key text, value jsonb not null default '[]', updated_at timestamptz default now(),
  primary key (school_id, key));
create table public.enquiries (
  id bigint generated always as identity primary key,
  school_id uuid not null references public.schools,
  parent_name text not null, phone text not null,
  email text, kind text default 'enquiry',
  child_name text, class_applied text, message text,
  created_at timestamptz default now(),
  constraint enquiry_limits check (
    kind in ('enquiry','admission') and char_length(parent_name) <= 120
    and char_length(phone) <= 30 and char_length(coalesce(message,'')) <= 2000));

alter table public.schools enable row level security;
alter table public.profiles enable row level security;
alter table public.school_data enable row level security;
alter table public.enquiries enable row level security;

create function public.my_school() returns uuid language sql stable security definer
set search_path = public as $$ select school_id from public.profiles where id = auth.uid() $$;

create policy "own profile" on public.profiles for select to authenticated using (id = auth.uid());
create policy "own school" on public.schools for select to authenticated using (id = public.my_school());
create function public.my_role() returns text language sql stable security definer
set search_path = public as $$ select role from public.profiles where id = auth.uid() $$;
-- Finance and fee keys are readable/writable by admin and hr only; canteen and the rest by all staff.
create function public.key_ok(k text) returns boolean language sql stable as $$
  select k not in ('fees','feeparts','billing','otherfees','accounts','finpay') or public.my_role() in ('admin','hr') $$;
drop policy if exists "staff read data" on public.school_data;
drop policy if exists "staff insert data" on public.school_data;
drop policy if exists "staff update data" on public.school_data;
create policy "staff read data" on public.school_data for select to authenticated using (school_id = public.my_school() and public.key_ok(key));
create policy "staff insert data" on public.school_data for insert to authenticated with check (school_id = public.my_school() and public.key_ok(key));
create policy "staff update data" on public.school_data for update to authenticated
  using (school_id = public.my_school() and public.key_ok(key)) with check (school_id = public.my_school() and public.key_ok(key));
create policy "public can send enquiry" on public.enquiries for insert to anon, authenticated with check (true);
create policy "staff read enquiries" on public.enquiries for select to authenticated using (school_id = public.my_school());
-- Next: run create-admin.sql after creating your first user.

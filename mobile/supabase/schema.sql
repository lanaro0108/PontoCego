-- Initial schema for the Ponto Cego Flutter Supabase integration.
-- Run this once in the Supabase SQL Editor before launching the online app.

create extension if not exists pgcrypto;

create table if not exists public.ponto_cego_organizations (
  id text primary key,
  name text not null
);

insert into public.ponto_cego_organizations (id, name)
values ('senai-demo', 'SENAI · Unidade demonstrativa')
on conflict (id) do update set name = excluded.name;

create table if not exists public.ponto_cego_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null,
  email text not null,
  organization_id text not null references public.ponto_cego_organizations (id)
);

-- Keep profile setup idempotent if this script is reapplied.
alter table public.ponto_cego_profiles
  add column if not exists name text,
  add column if not exists email text,
  add column if not exists organization_id text references public.ponto_cego_organizations (id);

create or replace function public.ponto_cego_create_community_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.ponto_cego_profiles (id, name, email, organization_id)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data ->> 'name', ''), 'Pessoa'),
    coalesce(new.email, ''),
    'senai-demo'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists ponto_cego_auth_user_created on auth.users;
-- Remove the trigger from the earlier schema, which targeted legacy public tables.
drop trigger if exists on_auth_user_created on auth.users;
create trigger ponto_cego_auth_user_created
  after insert on auth.users
  for each row execute procedure public.ponto_cego_create_community_profile();

-- Backfill profiles for accounts that already exist when this schema is applied.
insert into public.ponto_cego_profiles as existing (id, name, email, organization_id)
select
  id,
  coalesce(nullif(raw_user_meta_data ->> 'name', ''), 'Pessoa'),
  coalesce(email, ''),
  'senai-demo'
from auth.users
on conflict (id) do update
set name = coalesce(nullif(existing.name, ''), excluded.name),
    email = coalesce(nullif(existing.email, ''), excluded.email),
    organization_id = coalesce(nullif(existing.organization_id, ''), excluded.organization_id);

create table if not exists public.ponto_cego_locations (
  id uuid primary key default gen_random_uuid(),
  organization_id text not null references public.ponto_cego_organizations (id) on delete cascade,
  block text not null,
  room text not null
);

-- Keep location setup idempotent if this script is reapplied.
alter table public.ponto_cego_locations
  add column if not exists organization_id text references public.ponto_cego_organizations (id) on delete cascade,
  add column if not exists block text,
  add column if not exists room text;

update public.ponto_cego_locations
set organization_id = coalesce(organization_id, 'senai-demo'),
    block = coalesce(nullif(block, ''), 'Área comum'),
    room = coalesce(nullif(room, ''), id::text);

alter table public.ponto_cego_locations
  alter column organization_id set not null,
  alter column block set not null,
  alter column room set not null;

insert into public.ponto_cego_locations (id, organization_id, block, room)
values
  ('00000000-0000-4000-8000-000000000001', 'senai-demo', 'Bloco A', 'Entrada principal'),
  ('00000000-0000-4000-8000-000000000002', 'senai-demo', 'Bloco A', 'Corredor térreo'),
  ('00000000-0000-4000-8000-000000000003', 'senai-demo', 'Bloco A', 'Biblioteca'),
  ('00000000-0000-4000-8000-000000000004', 'senai-demo', 'Bloco B', 'Laboratório'),
  ('00000000-0000-4000-8000-000000000005', 'senai-demo', 'Bloco B', 'Salas de aula'),
  ('00000000-0000-4000-8000-000000000006', 'senai-demo', 'Área comum', 'Pátio'),
  ('00000000-0000-4000-8000-000000000007', 'senai-demo', 'Área comum', 'Cantina')
on conflict (id) do update
set organization_id = excluded.organization_id,
    block = excluded.block,
    room = excluded.room;

create table if not exists public.ponto_cego_reports (
  id uuid primary key default gen_random_uuid(),
  organization_id text not null references public.ponto_cego_organizations (id),
  author_id uuid not null references public.ponto_cego_profiles (id),
  location_id uuid not null references public.ponto_cego_locations (id),
  title text not null check (char_length(title) between 5 and 100),
  description text not null check (char_length(description) between 15 and 2000),
  category text not null check (category in ('mobility', 'signage', 'access', 'communication', 'other')),
  status text not null default 'open' check (status in ('open', 'review', 'progress', 'resolved')),
  created_at timestamptz not null default now(),
  photo_path text,
  updates jsonb not null default '[]'::jsonb,
  constraint reports_photo_path_matches_report check (
    photo_path is null or
    (split_part(photo_path, '/', 1) = organization_id and
     split_part(photo_path, '/', 2) = id::text)
  )
);

create index if not exists ponto_cego_reports_org_created_idx
  on public.ponto_cego_reports (organization_id, created_at desc);
create index if not exists ponto_cego_reports_author_idx
  on public.ponto_cego_reports (author_id);

create table if not exists public.ponto_cego_accessibility_preferences (
  user_id uuid primary key references public.ponto_cego_profiles (id) on delete cascade,
  high_contrast boolean not null default false,
  reduce_motion boolean not null default false
);

alter table public.ponto_cego_organizations enable row level security;
alter table public.ponto_cego_profiles enable row level security;
alter table public.ponto_cego_locations enable row level security;
alter table public.ponto_cego_reports enable row level security;
alter table public.ponto_cego_accessibility_preferences enable row level security;

grant select on public.ponto_cego_organizations, public.ponto_cego_profiles, public.ponto_cego_locations, public.ponto_cego_reports,
  public.ponto_cego_accessibility_preferences to authenticated;
grant insert, delete on public.ponto_cego_reports to authenticated;
grant update (photo_path) on public.ponto_cego_reports to authenticated;
grant insert, update on public.ponto_cego_accessibility_preferences to authenticated;
grant select, insert, delete on storage.objects to authenticated;

drop policy if exists "members read their organization" on public.ponto_cego_organizations;
create policy "members read their organization"
  on public.ponto_cego_organizations for select to authenticated
  using (id = (
    select p.organization_id from public.ponto_cego_profiles p
    where p.id = (select auth.uid())
  ));

drop policy if exists "users read their profile" on public.ponto_cego_profiles;
create policy "users read their profile"
  on public.ponto_cego_profiles for select to authenticated
  using (id = (select auth.uid()));

drop policy if exists "members read locations in their organization" on public.ponto_cego_locations;
create policy "members read locations in their organization"
  on public.ponto_cego_locations for select to authenticated
  using (organization_id = (
    select p.organization_id from public.ponto_cego_profiles p
    where p.id = (select auth.uid())
  ));

drop policy if exists "members read reports in their organization" on public.ponto_cego_reports;
create policy "members read reports in their organization"
  on public.ponto_cego_reports for select to authenticated
  using (organization_id = (
    select p.organization_id from public.ponto_cego_profiles p
    where p.id = (select auth.uid())
  ));

drop policy if exists "users create their own reports" on public.ponto_cego_reports;
create policy "users create their own reports"
  on public.ponto_cego_reports for insert to authenticated
  with check (
    author_id = (select auth.uid()) and
    organization_id = (
      select p.organization_id from public.ponto_cego_profiles p
      where p.id = (select auth.uid())
    ) and
    exists (
      select 1 from public.ponto_cego_locations l
      where l.id = ponto_cego_reports.location_id
        and l.organization_id = ponto_cego_reports.organization_id
    )
  );

drop policy if exists "authors add their report photo path" on public.ponto_cego_reports;
create policy "authors add their report photo path"
  on public.ponto_cego_reports for update to authenticated
  using (
    author_id = (select auth.uid()) and
    organization_id = (
      select p.organization_id from public.ponto_cego_profiles p
      where p.id = (select auth.uid())
    )
  )
  with check (
    author_id = (select auth.uid()) and
    organization_id = (
      select p.organization_id from public.ponto_cego_profiles p
      where p.id = (select auth.uid())
    ) and
    (photo_path is null or
      (split_part(photo_path, '/', 1) = organization_id and
       split_part(photo_path, '/', 2) = id::text))
  );

drop policy if exists "authors can remove their reports" on public.ponto_cego_reports;
create policy "authors can remove their reports"
  on public.ponto_cego_reports for delete to authenticated
  using (
    author_id = (select auth.uid()) and
    organization_id = (
      select p.organization_id from public.ponto_cego_profiles p
      where p.id = (select auth.uid())
    )
  );

drop policy if exists "users manage their own accessibility preferences" on public.ponto_cego_accessibility_preferences;
create policy "users manage their own accessibility preferences"
  on public.ponto_cego_accessibility_preferences for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'ponto-cego-report-photos',
  'ponto-cego-report-photos',
  false,
  1048576,
  array['image/jpeg', 'image/png', 'image/webp']::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "ponto cego members view report photos" on storage.objects;
create policy "ponto cego members view report photos"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'ponto-cego-report-photos' and
    (storage.foldername(name))[1] = (
      select p.organization_id from public.ponto_cego_profiles p
      where p.id = (select auth.uid())
    )
  );

drop policy if exists "ponto cego authors upload report photos" on storage.objects;
create policy "ponto cego authors upload report photos"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'ponto-cego-report-photos' and
    exists (
      select 1 from public.ponto_cego_reports r
      where r.id::text = (storage.foldername(name))[2]
        and r.organization_id = (storage.foldername(name))[1]
        and r.author_id = (select auth.uid())
    )
  );

drop policy if exists "ponto cego authors delete report photos" on storage.objects;
create policy "ponto cego authors delete report photos"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'ponto-cego-report-photos' and
    exists (
      select 1 from public.ponto_cego_reports r
      where r.id::text = (storage.foldername(name))[2]
        and r.organization_id = (storage.foldername(name))[1]
        and r.author_id = (select auth.uid())
    )
  );


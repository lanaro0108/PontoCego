-- Ponto Cego MVP schema for Supabase (PostgreSQL + RLS + atomic RPCs).
-- Apply this script in the Supabase SQL Editor before running online mode.
-- Replaces earlier SENAI pilot demo references with OpenStreetMap-backed locations.

create extension if not exists pgcrypto;

-- 1. Organizations
create table if not exists public.ponto_cego_organizations (
  id text primary key,
  name text not null
);

insert into public.ponto_cego_organizations (id, name)
values ('osm-community', 'Comunidade Ponto Cego · OpenStreetMap')
on conflict (id) do update set name = excluded.name;

-- 2. Global configurable settings
create table if not exists public.ponto_cego_app_settings (
  id integer primary key default 1 check (id = 1),
  points_per_approved_report integer not null default 50 check (points_per_approved_report > 0),
  redemption_validity_days integer not null default 30 check (redemption_validity_days > 0),
  updated_at timestamptz not null default now()
);

insert into public.ponto_cego_app_settings (id, points_per_approved_report, redemption_validity_days)
values (1, 50, 30)
on conflict (id) do nothing;

-- 3. User profiles with roles and authorized public alias
create table if not exists public.ponto_cego_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null,
  public_alias text not null default 'Pessoa participante',
  ranking_visible boolean not null default true,
  email text not null,
  role text not null default 'user' check (role in ('user', 'partner', 'admin')),
  organization_id text not null references public.ponto_cego_organizations (id)
);

alter table public.ponto_cego_profiles
  add column if not exists name text,
  add column if not exists public_alias text,
  add column if not exists ranking_visible boolean not null default true,
  add column if not exists email text,
  add column if not exists role text not null default 'user',
  add column if not exists organization_id text references public.ponto_cego_organizations (id);

update public.ponto_cego_profiles
set organization_id = 'osm-community'
where organization_id is null or organization_id = 'senai-demo';

update public.ponto_cego_profiles
set public_alias = coalesce(
  nullif(public_alias, ''),
  concat(split_part(coalesce(nullif(name, ''), 'Pessoa'), ' ', 1), ' #', substr(id::text, 1, 4))
)
where public_alias is null or public_alias = '';

alter table public.ponto_cego_profiles
  alter column name set not null,
  alter column public_alias set not null,
  alter column email set not null,
  alter column role set not null,
  alter column organization_id set not null;

-- Remove obsolete SENAI demo organization if unused
delete from public.ponto_cego_organizations where id = 'senai-demo';

create or replace function public.ponto_cego_default_alias(p_name text, p_user_id uuid)
returns text
language sql
immutable
as $$
  select concat(
    coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'Pessoa'),
    ' #',
    substr(p_user_id::text, 1, 4)
  );
$$;

create or replace function public.ponto_cego_create_community_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  v_name := coalesce(nullif(trim(new.raw_user_meta_data ->> 'name'), ''), 'Pessoa');
  insert into public.ponto_cego_profiles (id, name, public_alias, ranking_visible, email, role, organization_id)
  values (
    new.id,
    v_name,
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'public_alias'), ''),
      public.ponto_cego_default_alias(v_name, new.id)
    ),
    true,
    coalesce(new.email, ''),
    'user',
    'osm-community'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists ponto_cego_auth_user_created on auth.users;
drop trigger if exists on_auth_user_created on auth.users;
create trigger ponto_cego_auth_user_created
  after insert on auth.users
  for each row execute procedure public.ponto_cego_create_community_profile();

insert into public.ponto_cego_profiles as existing (id, name, public_alias, email, role, organization_id)
select
  id,
  coalesce(nullif(trim(raw_user_meta_data ->> 'name'), ''), 'Pessoa'),
  public.ponto_cego_default_alias(coalesce(nullif(trim(raw_user_meta_data ->> 'name'), ''), 'Pessoa'), id),
  coalesce(email, ''),
  'user',
  'osm-community'
from auth.users
on conflict (id) do update
set name = coalesce(nullif(existing.name, ''), excluded.name),
    public_alias = coalesce(nullif(existing.public_alias, ''), excluded.public_alias),
    email = coalesce(nullif(existing.email, ''), excluded.email),
    organization_id = coalesce(nullif(existing.organization_id, ''), excluded.organization_id);

-- Helper role checks
create or replace function public.ponto_cego_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.ponto_cego_profiles p
    where p.id = (select auth.uid()) and p.role = 'admin'
  );
$$;

create or replace function public.ponto_cego_current_org()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.organization_id from public.ponto_cego_profiles p
  where p.id = (select auth.uid());
$$;

-- 4. Locations (OpenStreetMap Nominatim backed + public reference points)
create table if not exists public.ponto_cego_locations (
  id uuid primary key default gen_random_uuid(),
  organization_id text not null references public.ponto_cego_organizations (id) on delete cascade,
  block text not null,
  room text not null,
  osm_place_id text,
  osm_display_name text,
  city text,
  neighborhood text,
  latitude double precision,
  longitude double precision,
  source text not null default 'osm'
);

alter table public.ponto_cego_locations
  add column if not exists organization_id text references public.ponto_cego_organizations (id) on delete cascade,
  add column if not exists block text,
  add column if not exists room text,
  add column if not exists osm_place_id text,
  add column if not exists osm_display_name text,
  add column if not exists city text,
  add column if not exists neighborhood text,
  add column if not exists latitude double precision,
  add column if not exists longitude double precision,
  add column if not exists source text not null default 'osm';

update public.ponto_cego_locations
set organization_id = 'osm-community'
where organization_id is null or organization_id = 'senai-demo';

create unique index if not exists ponto_cego_locations_org_osm_idx
  on public.ponto_cego_locations (organization_id, osm_place_id)
  where osm_place_id is not null;

insert into public.ponto_cego_locations (
  id, organization_id, block, room, osm_place_id, osm_display_name, city, neighborhood, latitude, longitude, source
)
values
  (
    '00000000-0000-4000-8000-000000000001',
    'osm-community',
    'São Paulo · Sé',
    'Praça da Sé (OpenStreetMap)',
    'osm-relation-praca-se',
    'Praça da Sé, Sé, São Paulo, SP, Brasil',
    'São Paulo',
    'Sé',
    -23.55052,
    -46.63331,
    'osm'
  ),
  (
    '00000000-0000-4000-8000-000000000002',
    'osm-community',
    'São Paulo · Bela Vista',
    'Avenida Paulista · MASP (OpenStreetMap)',
    'osm-way-paulista-masp',
    'Avenida Paulista, Bela Vista, São Paulo, SP, Brasil',
    'São Paulo',
    'Bela Vista',
    -23.56141,
    -46.65588,
    'osm'
  ),
  (
    '00000000-0000-4000-8000-000000000003',
    'osm-community',
    'São Paulo · Vila Mariana',
    'Parque Ibirapuera · Portão Principal (OpenStreetMap)',
    'osm-way-ibirapuera',
    'Parque Ibirapuera, Vila Mariana, São Paulo, SP, Brasil',
    'São Paulo',
    'Vila Mariana',
    -23.58742,
    -46.65763,
    'osm'
  ),
  (
    '00000000-0000-4000-8000-000000000004',
    'osm-community',
    'São Paulo · Luz',
    'Estação da Luz · Acesso Calçada (OpenStreetMap)',
    'osm-node-estacao-luz',
    'Estação da Luz, Luz, São Paulo, SP, Brasil',
    'São Paulo',
    'Luz',
    -23.53503,
    -46.63529,
    'osm'
  ),
  (
    '00000000-0000-4000-8000-000000000005',
    'osm-community',
    'Curitiba · Centro',
    'Praça Tiradentes (OpenStreetMap)',
    'osm-way-praca-tiradentes-cwb',
    'Praça Tiradentes, Centro, Curitiba, PR, Brasil',
    'Curitiba',
    'Centro',
    -25.42895,
    -49.27158,
    'osm'
  ),
  (
    '00000000-0000-4000-8000-000000000006',
    'osm-community',
    'Belo Horizonte · Centro',
    'Praça Sete de Setembro (OpenStreetMap)',
    'osm-node-praca-sete-bh',
    'Praça Sete de Setembro, Centro, Belo Horizonte, MG, Brasil',
    'Belo Horizonte',
    'Centro',
    -19.91905,
    -43.93867,
    'osm'
  )
on conflict (id) do update
set organization_id = excluded.organization_id,
    block = excluded.block,
    room = excluded.room,
    osm_place_id = excluded.osm_place_id,
    osm_display_name = excluded.osm_display_name,
    city = excluded.city,
    neighborhood = excluded.neighborhood,
    latitude = excluded.latitude,
    longitude = excluded.longitude,
    source = excluded.source;

-- 5. Reports (moderation status separated from resolution status)
create table if not exists public.ponto_cego_reports (
  id uuid primary key default gen_random_uuid(),
  organization_id text not null references public.ponto_cego_organizations (id),
  author_id uuid not null references public.ponto_cego_profiles (id),
  location_id uuid not null references public.ponto_cego_locations (id),
  title text not null check (char_length(title) between 5 and 100),
  description text not null check (char_length(description) between 15 and 2000),
  category text not null check (category in ('mobility', 'signage', 'access', 'communication', 'other')),
  status text not null default 'open' check (status in ('open', 'review', 'progress', 'resolved')),
  moderation_status text not null default 'pending' check (moderation_status in ('pending', 'approved', 'rejected', 'duplicate')),
  expected_points integer not null default 50 check (expected_points > 0),
  moderated_by uuid references public.ponto_cego_profiles (id),
  moderated_at timestamptz,
  moderation_note text,
  duplicate_of_report_id uuid references public.ponto_cego_reports (id),
  public_area_label text not null default 'Área urbana pública',
  exact_location_detail text,
  created_at timestamptz not null default now(),
  photo_path text,
  updates jsonb not null default '[]'::jsonb,
  constraint reports_photo_path_matches_report check (
    photo_path is null or
    (split_part(photo_path, '/', 1) = organization_id and
     split_part(photo_path, '/', 2) = id::text)
  )
);

alter table public.ponto_cego_reports
  add column if not exists moderation_status text not null default 'pending',
  add column if not exists expected_points integer not null default 50,
  add column if not exists moderated_by uuid references public.ponto_cego_profiles (id),
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text,
  add column if not exists duplicate_of_report_id uuid references public.ponto_cego_reports (id),
  add column if not exists public_area_label text not null default 'Área urbana pública',
  add column if not exists exact_location_detail text;

create index if not exists ponto_cego_reports_org_created_idx
  on public.ponto_cego_reports (organization_id, created_at desc);
create index if not exists ponto_cego_reports_author_idx
  on public.ponto_cego_reports (author_id);
create index if not exists ponto_cego_reports_moderation_idx
  on public.ponto_cego_reports (organization_id, moderation_status);

-- 6. Accessibility preferences
create table if not exists public.ponto_cego_accessibility_preferences (
  user_id uuid primary key references public.ponto_cego_profiles (id) on delete cascade,
  high_contrast boolean not null default false,
  reduce_motion boolean not null default false,
  large_text boolean not null default false
);

alter table public.ponto_cego_accessibility_preferences
  add column if not exists large_text boolean not null default false;

-- 7. Partner companies, offers & redemptions
create table if not exists public.ponto_cego_partners (
  id uuid primary key default gen_random_uuid(),
  organization_id text not null references public.ponto_cego_organizations (id),
  owner_user_id uuid not null references public.ponto_cego_profiles (id) on delete cascade,
  company_name text not null check (char_length(company_name) between 2 and 120),
  document_id text not null check (char_length(document_id) between 5 and 30),
  city text not null check (char_length(city) between 2 and 80),
  neighborhood text not null default '',
  public_region_label text not null default '',
  osm_place_id text,
  commercial_contact text not null check (char_length(commercial_contact) between 4 and 120),
  responsible_name text not null check (char_length(responsible_name) between 2 and 100),
  accessibility_summary text not null default '',
  approval_status text not null default 'pending' check (approval_status in ('pending', 'approved', 'rejected')),
  review_note text,
  reviewed_by uuid references public.ponto_cego_profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists ponto_cego_partners_owner_unique_idx
  on public.ponto_cego_partners (owner_user_id);

create table if not exists public.ponto_cego_partner_offers (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid not null references public.ponto_cego_partners (id) on delete cascade,
  title text not null check (char_length(title) between 3 and 120),
  description text not null check (char_length(description) between 10 and 1000),
  points_cost integer not null check (points_cost > 0),
  stock_total integer not null check (stock_total >= 0),
  stock_remaining integer not null check (stock_remaining >= 0 and stock_remaining <= stock_total),
  valid_until timestamptz not null,
  usage_terms text not null check (char_length(usage_terms) between 5 and 1000),
  accessibility_info text not null check (char_length(accessibility_info) between 5 and 500),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists ponto_cego_offers_partner_idx
  on public.ponto_cego_partner_offers (partner_id, is_active);

create table if not exists public.ponto_cego_redemptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.ponto_cego_profiles (id) on delete cascade,
  offer_id uuid not null references public.ponto_cego_partner_offers (id),
  partner_id uuid not null references public.ponto_cego_partners (id),
  idempotency_key text not null,
  code text not null unique,
  points_spent integer not null check (points_spent > 0),
  status text not null default 'active' check (status in ('active', 'used', 'cancelled', 'expired')),
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  used_at timestamptz,
  used_by uuid references public.ponto_cego_profiles (id),
  cancelled_at timestamptz,
  refunded_at timestamptz,
  unique (user_id, idempotency_key)
);

create index if not exists ponto_cego_redemptions_user_idx
  on public.ponto_cego_redemptions (user_id, created_at desc);
create index if not exists ponto_cego_redemptions_partner_idx
  on public.ponto_cego_redemptions (partner_id, created_at desc);

-- 8. Point ledger (idempotent credits, debits, refunds)
create table if not exists public.ponto_cego_point_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.ponto_cego_profiles (id) on delete cascade,
  type text not null check (type in ('credit_report', 'debit_redemption', 'refund_redemption')),
  amount integer not null check (amount <> 0),
  report_id uuid references public.ponto_cego_reports (id) on delete set null,
  redemption_id uuid references public.ponto_cego_redemptions (id) on delete set null,
  note text not null,
  created_at timestamptz not null default now()
);

create unique index if not exists ponto_cego_tx_unique_report_credit
  on public.ponto_cego_point_transactions (report_id)
  where type = 'credit_report' and report_id is not null;

create unique index if not exists ponto_cego_tx_unique_redemption_type
  on public.ponto_cego_point_transactions (redemption_id, type)
  where redemption_id is not null;

create index if not exists ponto_cego_tx_user_idx
  on public.ponto_cego_point_transactions (user_id, created_at desc);

-- 9. RLS enable & least-privilege grants
alter table public.ponto_cego_organizations enable row level security;
alter table public.ponto_cego_app_settings enable row level security;
alter table public.ponto_cego_profiles enable row level security;
alter table public.ponto_cego_locations enable row level security;
alter table public.ponto_cego_reports enable row level security;
alter table public.ponto_cego_accessibility_preferences enable row level security;
alter table public.ponto_cego_partners enable row level security;
alter table public.ponto_cego_partner_offers enable row level security;
alter table public.ponto_cego_redemptions enable row level security;
alter table public.ponto_cego_point_transactions enable row level security;

revoke all on all tables in schema public from anon, authenticated;

grant select on public.ponto_cego_organizations, public.ponto_cego_app_settings, public.ponto_cego_profiles,
  public.ponto_cego_locations, public.ponto_cego_reports, public.ponto_cego_accessibility_preferences,
  public.ponto_cego_partners, public.ponto_cego_partner_offers, public.ponto_cego_redemptions,
  public.ponto_cego_point_transactions to authenticated;

grant update (name, public_alias, ranking_visible) on public.ponto_cego_profiles to authenticated;
grant insert, delete on public.ponto_cego_reports to authenticated;
grant update (photo_path) on public.ponto_cego_reports to authenticated;
grant insert, update on public.ponto_cego_accessibility_preferences to authenticated;
grant insert, update (company_name, document_id, city, neighborhood, public_region_label, osm_place_id, commercial_contact, responsible_name, accessibility_summary)
  on public.ponto_cego_partners to authenticated;
grant insert, update, delete on public.ponto_cego_partner_offers to authenticated;
grant select, insert, delete on storage.objects to authenticated;

-- 10. Policies
drop policy if exists "members read their organization" on public.ponto_cego_organizations;
create policy "members read their organization"
  on public.ponto_cego_organizations for select to authenticated
  using (id = public.ponto_cego_current_org());

drop policy if exists "authenticated read app settings" on public.ponto_cego_app_settings;
create policy "authenticated read app settings"
  on public.ponto_cego_app_settings for select to authenticated
  using (true);

drop policy if exists "users read their profile" on public.ponto_cego_profiles;
create policy "users read their profile"
  on public.ponto_cego_profiles for select to authenticated
  using (id = (select auth.uid()) or public.ponto_cego_is_admin());

drop policy if exists "users update own safe profile fields" on public.ponto_cego_profiles;
create policy "users update own safe profile fields"
  on public.ponto_cego_profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists "members read locations in their organization" on public.ponto_cego_locations;
create policy "members read locations in their organization"
  on public.ponto_cego_locations for select to authenticated
  using (organization_id = public.ponto_cego_current_org());

-- Reports privacy: authors and admins read full rows (including exact_location_detail and photo_path).
-- Community overview uses ponto_cego_list_community_reports() RPC which strips exact details and private photo paths.
drop policy if exists "members read reports in their organization" on public.ponto_cego_reports;
drop policy if exists "authors and admins read full reports" on public.ponto_cego_reports;
create policy "authors and admins read full reports"
  on public.ponto_cego_reports for select to authenticated
  using (
    organization_id = public.ponto_cego_current_org()
    and (author_id = (select auth.uid()) or public.ponto_cego_is_admin())
  );

drop policy if exists "users create their own reports" on public.ponto_cego_reports;
create policy "users create their own reports"
  on public.ponto_cego_reports for insert to authenticated
  with check (
    author_id = (select auth.uid()) and
    moderation_status = 'pending' and
    status = 'open' and
    organization_id = public.ponto_cego_current_org() and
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
    organization_id = public.ponto_cego_current_org()
  )
  with check (
    author_id = (select auth.uid()) and
    organization_id = public.ponto_cego_current_org() and
    (photo_path is null or
      (split_part(photo_path, '/', 1) = organization_id and
       split_part(photo_path, '/', 2) = id::text))
  );

drop policy if exists "authors can remove their pending reports" on public.ponto_cego_reports;
drop policy if exists "authors can remove their reports" on public.ponto_cego_reports;
create policy "authors can remove their pending reports"
  on public.ponto_cego_reports for delete to authenticated
  using (
    author_id = (select auth.uid()) and
    moderation_status = 'pending' and
    organization_id = public.ponto_cego_current_org()
  );

drop policy if exists "users manage their own accessibility preferences" on public.ponto_cego_accessibility_preferences;
create policy "users manage their own accessibility preferences"
  on public.ponto_cego_accessibility_preferences for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Partners RLS: owners read/create/edit only their own company; admins read all;
-- approved partner public info is queried via ponto_cego_list_public_catalog().
drop policy if exists "owners and admins read partners" on public.ponto_cego_partners;
create policy "owners and admins read partners"
  on public.ponto_cego_partners for select to authenticated
  using (
    owner_user_id = (select auth.uid()) or public.ponto_cego_is_admin()
  );

drop policy if exists "users submit own partner request" on public.ponto_cego_partners;
create policy "users submit own partner request"
  on public.ponto_cego_partners for insert to authenticated
  with check (
    owner_user_id = (select auth.uid()) and
    organization_id = public.ponto_cego_current_org() and
    approval_status = 'pending'
  );

drop policy if exists "owners update own partner profile" on public.ponto_cego_partners;
create policy "owners update own partner profile"
  on public.ponto_cego_partners for update to authenticated
  using (owner_user_id = (select auth.uid()))
  with check (owner_user_id = (select auth.uid()));

-- Offers RLS: owners of approved partners manage only their own offers.
drop policy if exists "read approved active offers or own offers" on public.ponto_cego_partner_offers;
create policy "read approved active offers or own offers"
  on public.ponto_cego_partner_offers for select to authenticated
  using (
    public.ponto_cego_is_admin() or
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id and p.owner_user_id = (select auth.uid())
    ) or
    (
      is_active = true and
      stock_remaining > 0 and
      valid_until > now() and
      exists (
        select 1 from public.ponto_cego_partners p
        where p.id = partner_id and p.approval_status = 'approved'
      )
    )
  );

drop policy if exists "approved partner owners insert offers" on public.ponto_cego_partner_offers;
create policy "approved partner owners insert offers"
  on public.ponto_cego_partner_offers for insert to authenticated
  with check (
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id
        and p.owner_user_id = (select auth.uid())
        and p.approval_status = 'approved'
    )
  );

drop policy if exists "approved partner owners update own offers" on public.ponto_cego_partner_offers;
create policy "approved partner owners update own offers"
  on public.ponto_cego_partner_offers for update to authenticated
  using (
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id
        and p.owner_user_id = (select auth.uid())
        and p.approval_status = 'approved'
    )
  )
  with check (
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id
        and p.owner_user_id = (select auth.uid())
        and p.approval_status = 'approved'
    )
  );

drop policy if exists "approved partner owners delete own offers" on public.ponto_cego_partner_offers;
create policy "approved partner owners delete own offers"
  on public.ponto_cego_partner_offers for delete to authenticated
  using (
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id
        and p.owner_user_id = (select auth.uid())
        and p.approval_status = 'approved'
    )
  );

-- Redemptions RLS: user reads own; partner owner reads only redemptions for own partner_id; admin reads all.
drop policy if exists "read own or own-partner redemptions" on public.ponto_cego_redemptions;
create policy "read own or own-partner redemptions"
  on public.ponto_cego_redemptions for select to authenticated
  using (
    user_id = (select auth.uid()) or
    public.ponto_cego_is_admin() or
    exists (
      select 1 from public.ponto_cego_partners p
      where p.id = partner_id and p.owner_user_id = (select auth.uid())
    )
  );

-- Point transactions RLS: user reads own; admin reads all.
drop policy if exists "users read own point transactions" on public.ponto_cego_point_transactions;
create policy "users read own point transactions"
  on public.ponto_cego_point_transactions for select to authenticated
  using (user_id = (select auth.uid()) or public.ponto_cego_is_admin());

-- 11. Private storage bucket & privacy-preserving photo policies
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
drop policy if exists "ponto cego authors and admins view report photos" on storage.objects;
create policy "ponto cego authors and admins view report photos"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'ponto-cego-report-photos' and
    (
      public.ponto_cego_is_admin() or
      exists (
        select 1 from public.ponto_cego_reports r
        where r.id::text = (storage.foldername(name))[2]
          and r.organization_id = (storage.foldername(name))[1]
          and r.author_id = (select auth.uid())
      )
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

-- 12. Server-authoritative RPCs

-- Upsert an OpenStreetMap Nominatim location safely for authenticated users
create or replace function public.ponto_cego_ensure_osm_location(
  p_osm_place_id text,
  p_block text,
  p_room text,
  p_osm_display_name text,
  p_city text,
  p_neighborhood text,
  p_latitude double precision,
  p_longitude double precision
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org text;
  v_loc_id uuid;
begin
  v_org := public.ponto_cego_current_org();
  if v_org is null then
    raise exception 'Perfil não encontrado.';
  end if;

  select id into v_loc_id
  from public.ponto_cego_locations
  where organization_id = v_org and osm_place_id = p_osm_place_id
  limit 1;

  if v_loc_id is not null then
    return v_loc_id;
  end if;

  insert into public.ponto_cego_locations (
    organization_id, block, room, osm_place_id, osm_display_name, city, neighborhood, latitude, longitude, source
  )
  values (
    v_org,
    left(trim(p_block), 120),
    left(trim(p_room), 160),
    left(trim(p_osm_place_id), 120),
    left(trim(p_osm_display_name), 300),
    left(trim(coalesce(p_city, '')), 100),
    left(trim(coalesce(p_neighborhood, '')), 100),
    p_latitude,
    p_longitude,
    'osm'
  )
  on conflict (organization_id, osm_place_id) where osm_place_id is not null
  do update set block = excluded.block
  returning id into v_loc_id;

  return v_loc_id;
end;
$$;

-- Privacy-preserving community report feed (masks exact details and private photos for other users)
create or replace function public.ponto_cego_list_community_reports()
returns table (
  id uuid,
  organization_id text,
  author_id uuid,
  is_own boolean,
  location_id uuid,
  location_block text,
  location_room text,
  location_city text,
  location_neighborhood text,
  public_area_label text,
  title text,
  description text,
  category text,
  status text,
  moderation_status text,
  expected_points integer,
  moderation_note text,
  duplicate_of_report_id uuid,
  created_at timestamptz,
  photo_path text,
  updates jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select (select auth.uid()) as uid,
           public.ponto_cego_current_org() as org_id,
           public.ponto_cego_is_admin() as is_admin
  )
  select
    r.id,
    r.organization_id,
    case when r.author_id = me.uid or me.is_admin then r.author_id else '00000000-0000-0000-0000-000000000000'::uuid end as author_id,
    (r.author_id = me.uid) as is_own,
    r.location_id,
    coalesce(nullif(l.city, ''), l.block) as location_block,
    case
      when r.author_id = me.uid or me.is_admin then l.room
      else coalesce(nullif(l.neighborhood, ''), r.public_area_label)
    end as location_room,
    l.city as location_city,
    l.neighborhood as location_neighborhood,
    r.public_area_label,
    r.title,
    r.description,
    r.category,
    r.status,
    r.moderation_status,
    r.expected_points,
    r.moderation_note,
    r.duplicate_of_report_id,
    r.created_at,
    case when r.author_id = me.uid or me.is_admin then r.photo_path else null end as photo_path,
    r.updates
  from public.ponto_cego_reports r
  join public.ponto_cego_locations l on l.id = r.location_id
  cross join me
  where r.organization_id = me.org_id
    and (
      r.author_id = me.uid
      or me.is_admin
      or r.moderation_status = 'approved'
    )
  order by r.created_at desc;
$$;

-- Configure points per approved report (admin only)
create or replace function public.ponto_cego_update_points_setting(p_points integer)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.ponto_cego_is_admin() then
    raise exception 'Apenas administradores podem alterar a pontuação.';
  end if;
  if p_points is null or p_points <= 0 or p_points > 10000 then
    raise exception 'Informe uma pontuação válida entre 1 e 10000.';
  end if;

  update public.ponto_cego_app_settings
  set points_per_approved_report = p_points,
      updated_at = now()
  where id = 1;

  return p_points;
end;
$$;

-- Moderate report (approve / reject / duplicate) + separate resolution status update, atomic & idempotent
create or replace function public.ponto_cego_moderate_report(
  p_report_id uuid,
  p_moderation_status text,
  p_note text default '',
  p_duplicate_of_report_id uuid default null,
  p_resolution_status text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := (select auth.uid());
  v_report public.ponto_cego_reports%rowtype;
  v_points integer;
  v_new_resolution text;
  v_credited boolean := false;
  v_updates jsonb;
begin
  if not public.ponto_cego_is_admin() then
    raise exception 'Apenas moderadores autorizados podem validar relatos.';
  end if;

  if p_moderation_status not in ('pending', 'approved', 'rejected', 'duplicate') then
    raise exception 'Estado de moderação inválido.';
  end if;

  if p_moderation_status = 'duplicate' and p_duplicate_of_report_id = p_report_id then
    raise exception 'Um relato não pode ser duplicado de si mesmo.';
  end if;

  select * into v_report
  from public.ponto_cego_reports
  where id = p_report_id
  for update;

  if not found then
    raise exception 'Relato não encontrado.';
  end if;

  v_new_resolution := coalesce(nullif(p_resolution_status, ''), v_report.status);
  if v_new_resolution not in ('open', 'review', 'progress', 'resolved') then
    raise exception 'Andamento de resolução inválido.';
  end if;

  v_updates := coalesce(v_report.updates, '[]'::jsonb) || jsonb_build_array(
    jsonb_build_object(
      'status', v_new_resolution,
      'note', coalesce(
        nullif(trim(p_note), ''),
        case p_moderation_status
          when 'approved' then 'Relato aprovado pela moderação.'
          when 'rejected' then 'Relato não aprovado na moderação.'
          when 'duplicate' then 'Relato marcado como duplicado pela moderação.'
          else 'Andamento atualizado pela moderação.'
        end
      ),
      'at', now()
    )
  );

  update public.ponto_cego_reports
  set moderation_status = p_moderation_status,
      status = v_new_resolution,
      moderated_by = v_admin_id,
      moderated_at = now(),
      moderation_note = nullif(trim(p_note), ''),
      duplicate_of_report_id = case when p_moderation_status = 'duplicate' then p_duplicate_of_report_id else null end,
      updates = v_updates
  where id = p_report_id;

  if p_moderation_status = 'approved' then
    v_points := coalesce(v_report.expected_points, (select points_per_approved_report from public.ponto_cego_app_settings where id = 1), 50);
    insert into public.ponto_cego_point_transactions (user_id, type, amount, report_id, note)
    values (
      v_report.author_id,
      'credit_report',
      v_points,
      v_report.id,
      concat('Crédito por relato aprovado: ', v_report.title)
    )
    on conflict (report_id) where type = 'credit_report' and report_id is not null
    do nothing;

    v_credited := found;
  end if;

  return jsonb_build_object(
    'report_id', p_report_id,
    'moderation_status', p_moderation_status,
    'resolution_status', v_new_resolution,
    'credited_now', v_credited
  );
end;
$$;

-- Admin review partner application
create or replace function public.ponto_cego_review_partner(
  p_partner_id uuid,
  p_decision text,
  p_note text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := (select auth.uid());
  v_partner public.ponto_cego_partners%rowtype;
begin
  if not public.ponto_cego_is_admin() then
    raise exception 'Apenas administradores podem aprovar ou rejeitar empresas parceiras.';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decisão inválida.';
  end if;

  select * into v_partner
  from public.ponto_cego_partners
  where id = p_partner_id
  for update;

  if not found then
    raise exception 'Solicitação de parceria não encontrada.';
  end if;

  update public.ponto_cego_partners
  set approval_status = p_decision,
      review_note = nullif(trim(p_note), ''),
      reviewed_by = v_admin_id,
      reviewed_at = now(),
      updated_at = now()
  where id = p_partner_id;

  if p_decision = 'approved' then
    update public.ponto_cego_profiles
    set role = case when role = 'admin' then 'admin' else 'partner' end
    where id = v_partner.owner_user_id;
  end if;

  return jsonb_build_object(
    'partner_id', p_partner_id,
    'approval_status', p_decision
  );
end;
$$;

-- Public catalog of approved partners and active offers (preserves private registration data)
create or replace function public.ponto_cego_list_public_catalog()
returns table (
  offer_id uuid,
  partner_id uuid,
  company_name text,
  city text,
  public_region_label text,
  partner_accessibility_summary text,
  title text,
  description text,
  points_cost integer,
  stock_total integer,
  stock_remaining integer,
  valid_until timestamptz,
  usage_terms text,
  accessibility_info text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    o.id as offer_id,
    p.id as partner_id,
    p.company_name,
    p.city,
    coalesce(nullif(p.public_region_label, ''), concat(p.city, case when p.neighborhood <> '' then ' · ' || p.neighborhood else '' end)) as public_region_label,
    p.accessibility_summary as partner_accessibility_summary,
    o.title,
    o.description,
    o.points_cost,
    o.stock_total,
    o.stock_remaining,
    o.valid_until,
    o.usage_terms,
    o.accessibility_info
  from public.ponto_cego_partner_offers o
  join public.ponto_cego_partners p on p.id = o.partner_id
  where p.approval_status = 'approved'
    and o.is_active = true
    and o.stock_remaining > 0
    and o.valid_until > now()
  order by o.points_cost asc, o.created_at desc;
$$;

-- Atomic redemption with row-level lock on user profile + offer and idempotency key
create or replace function public.ponto_cego_redeem_offer(
  p_offer_id uuid,
  p_idempotency_key text
)
returns public.ponto_cego_redemptions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_existing public.ponto_cego_redemptions%rowtype;
  v_offer public.ponto_cego_partner_offers%rowtype;
  v_partner public.ponto_cego_partners%rowtype;
  v_balance integer;
  v_validity_days integer;
  v_expires_at timestamptz;
  v_code text;
  v_redemption public.ponto_cego_redemptions%rowtype;
begin
  if v_user_id is null then
    raise exception 'Entre novamente para continuar.';
  end if;

  if nullif(trim(coalesce(p_idempotency_key, '')), '') is null then
    raise exception 'Chave de idempotência obrigatória.';
  end if;

  -- Lock user profile row to serialize concurrent redemptions by the same user
  perform 1 from public.ponto_cego_profiles where id = v_user_id for update;

  -- Return existing redemption if request was retried with same idempotency key
  select * into v_existing
  from public.ponto_cego_redemptions
  where user_id = v_user_id and idempotency_key = p_idempotency_key
  limit 1;

  if found then
    return v_existing;
  end if;

  select * into v_offer
  from public.ponto_cego_partner_offers
  where id = p_offer_id
  for update;

  if not found then
    raise exception 'Oferta não encontrada.';
  end if;

  select * into v_partner
  from public.ponto_cego_partners
  where id = v_offer.partner_id;

  if not found or v_partner.approval_status <> 'approved' then
    raise exception 'Esta empresa parceira não está ativa para resgates.';
  end if;

  if not v_offer.is_active or v_offer.valid_until <= now() then
    raise exception 'Esta oferta expirou ou foi pausada.';
  end if;

  if v_offer.stock_remaining <= 0 then
    raise exception 'Oferta esgotada.';
  end if;

  select coalesce(sum(amount), 0)::integer into v_balance
  from public.ponto_cego_point_transactions
  where user_id = v_user_id;

  if v_balance < v_offer.points_cost then
    raise exception 'Saldo insuficiente para este resgate.';
  end if;

  select coalesce(redemption_validity_days, 30) into v_validity_days
  from public.ponto_cego_app_settings where id = 1;

  v_expires_at := least(v_offer.valid_until, now() + make_interval(days => v_validity_days));
  v_code := concat('PC-', upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)));

  update public.ponto_cego_partner_offers
  set stock_remaining = stock_remaining - 1
  where id = v_offer.id;

  insert into public.ponto_cego_redemptions (
    user_id, offer_id, partner_id, idempotency_key, code, points_spent, status, expires_at
  )
  values (
    v_user_id, v_offer.id, v_partner.id, p_idempotency_key, v_code, v_offer.points_cost, 'active', v_expires_at
  )
  returning * into v_redemption;

  insert into public.ponto_cego_point_transactions (
    user_id, type, amount, redemption_id, note
  )
  values (
    v_user_id,
    'debit_redemption',
    -v_offer.points_cost,
    v_redemption.id,
    concat('Resgate: ', v_offer.title, ' (', v_partner.company_name, ')')
  );

  return v_redemption;
end;
$$;

-- Partner single-use code validation (restricted strictly to own offers)
create or replace function public.ponto_cego_validate_redemption_code(p_code text)
returns public.ponto_cego_redemptions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := (select auth.uid());
  v_partner public.ponto_cego_partners%rowtype;
  v_redemption public.ponto_cego_redemptions%rowtype;
begin
  if v_caller is null then
    raise exception 'Entre novamente para continuar.';
  end if;

  select * into v_partner
  from public.ponto_cego_partners
  where owner_user_id = v_caller and approval_status = 'approved'
  limit 1;

  if not found then
    raise exception 'Apenas empresas parceiras aprovadas podem validar códigos.';
  end if;

  select * into v_redemption
  from public.ponto_cego_redemptions
  where upper(code) = upper(trim(coalesce(p_code, '')))
  for update;

  if not found then
    raise exception 'Código de resgate não encontrado.';
  end if;

  if v_redemption.partner_id <> v_partner.id then
    raise exception 'Este código pertence a outra empresa parceira.';
  end if;

  if v_redemption.status = 'used' then
    raise exception 'Este código já foi utilizado.';
  end if;

  if v_redemption.status = 'cancelled' then
    raise exception 'Este resgate foi cancelado e não pode ser validado.';
  end if;

  if v_redemption.status = 'expired' or v_redemption.expires_at <= now() then
    raise exception 'Este código está expirado.';
  end if;

  update public.ponto_cego_redemptions
  set status = 'used',
      used_at = now(),
      used_by = v_caller
  where id = v_redemption.id
  returning * into v_redemption;

  return v_redemption;
end;
$$;

-- Cancel or settle expired redemption with full point refund
create or replace function public.ponto_cego_refund_redemption(
  p_redemption_id uuid,
  p_reason text default 'cancelled'
)
returns public.ponto_cego_redemptions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := (select auth.uid());
  v_redemption public.ponto_cego_redemptions%rowtype;
  v_new_status text;
begin
  if v_caller is null then
    raise exception 'Entre novamente para continuar.';
  end if;

  select * into v_redemption
  from public.ponto_cego_redemptions
  where id = p_redemption_id
  for update;

  if not found then
    raise exception 'Resgate não encontrado.';
  end if;

  if v_redemption.user_id <> v_caller and not public.ponto_cego_is_admin() then
    raise exception 'Você não tem permissão para alterar este resgate.';
  end if;

  if v_redemption.status <> 'active' then
    raise exception 'Somente resgates ativos podem ser cancelados ou estornados.';
  end if;

  v_new_status := case
    when v_redemption.expires_at <= now() or p_reason = 'expired' then 'expired'
    else 'cancelled'
  end;

  update public.ponto_cego_redemptions
  set status = v_new_status,
      cancelled_at = case when v_new_status = 'cancelled' then now() else cancelled_at end,
      refunded_at = now()
  where id = v_redemption.id
  returning * into v_redemption;

  update public.ponto_cego_partner_offers
  set stock_remaining = least(stock_total, stock_remaining + 1)
  where id = v_redemption.offer_id and valid_until > now();

  insert into public.ponto_cego_point_transactions (
    user_id, type, amount, redemption_id, note
  )
  values (
    v_redemption.user_id,
    'refund_redemption',
    v_redemption.points_spent,
    v_redemption.id,
    case when v_new_status = 'expired'
      then 'Estorno automático por expiração do resgate'
      else 'Estorno por cancelamento do resgate'
    end
  )
  on conflict (redemption_id, type) where redemption_id is not null
  do nothing;

  return v_redemption;
end;
$$;

-- Public-safe leaderboard RPC (returns only rank, authorized public alias, earned points & deterministic tiebreaker)
-- Redemptions reduce available balance only; ranking uses total earned points from valid contributions.
create or replace function public.ponto_cego_get_leaderboard()
returns table (
  rank_position bigint,
  public_alias text,
  earned_points bigint,
  approved_reports_count bigint,
  is_current_user boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  with stats as (
    select
      p.id as user_id,
      p.public_alias,
      p.ranking_visible,
      coalesce(sum(case when tx.type = 'credit_report' then tx.amount else 0 end), 0)::bigint as earned_points,
      count(case when tx.type = 'credit_report' then 1 end)::bigint as approved_reports_count,
      max(case when tx.type = 'credit_report' then tx.created_at end) as last_credit_at
    from public.ponto_cego_profiles p
    left join public.ponto_cego_point_transactions tx on tx.user_id = p.id
    where p.organization_id = coalesce(public.ponto_cego_current_org(), 'osm-community')
    group by p.id, p.public_alias, p.ranking_visible
  ),
  ranked as (
    select
      row_number() over (
        order by s.earned_points desc,
                 s.approved_reports_count desc,
                 s.last_credit_at asc nulls last,
                 s.user_id asc
      ) as rank_position,
      case
        when s.ranking_visible or s.user_id = (select auth.uid()) then s.public_alias
        else concat('Participante #', substr(s.user_id::text, 1, 4))
      end as public_alias,
      s.earned_points,
      s.approved_reports_count,
      coalesce(s.user_id = (select auth.uid()), false) as is_current_user
    from stats s
    where s.earned_points > 0 or s.user_id = (select auth.uid())
  )
  select rank_position, public_alias, earned_points, approved_reports_count, is_current_user
  from ranked
  order by rank_position asc;
$$;

-- User wallet summary (available balance, total earned, total spent, private rank position)
create or replace function public.ponto_cego_get_my_wallet()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with lb as (
    select * from public.ponto_cego_get_leaderboard()
  ),
  me_tx as (
    select
      coalesce(sum(amount), 0)::bigint as available_balance,
      coalesce(sum(case when type = 'credit_report' then amount else 0 end), 0)::bigint as earned_points,
      coalesce(sum(case when type = 'debit_redemption' then -amount else 0 end), 0)::bigint as spent_points,
      coalesce(sum(case when type = 'refund_redemption' then amount else 0 end), 0)::bigint as refunded_points
    from public.ponto_cego_point_transactions
    where user_id = (select auth.uid())
  )
  select jsonb_build_object(
    'available_balance', me_tx.available_balance,
    'earned_points', me_tx.earned_points,
    'spent_points', me_tx.spent_points,
    'refunded_points', me_tx.refunded_points,
    'rank_position', (select rank_position from lb where is_current_user limit 1),
    'approved_reports_count', coalesce((select approved_reports_count from lb where is_current_user limit 1), 0),
    'points_per_approved_report', coalesce((select points_per_approved_report from public.ponto_cego_app_settings where id = 1), 50)
  )
  from me_tx;
$$;

-- Allow rejected partner owner to resubmit after updating company info
create or replace function public.ponto_cego_resubmit_partner()
returns public.ponto_cego_partners
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := (select auth.uid());
  v_partner public.ponto_cego_partners%rowtype;
begin
  if v_caller is null then
    raise exception 'Entre novamente para continuar.';
  end if;

  update public.ponto_cego_partners
  set approval_status = 'pending',
      review_note = null,
      reviewed_by = null,
      reviewed_at = null,
      updated_at = now()
  where owner_user_id = v_caller
    and approval_status = 'rejected'
  returning * into v_partner;

  if not found then
    raise exception 'Somente solicitações rejeitadas podem ser reenviadas.';
  end if;

  return v_partner;
end;
$$;

grant execute on function
  public.ponto_cego_ensure_osm_location(text, text, text, text, text, text, double precision, double precision),
  public.ponto_cego_list_community_reports(),
  public.ponto_cego_update_points_setting(integer),
  public.ponto_cego_moderate_report(uuid, text, text, uuid, text),
  public.ponto_cego_review_partner(uuid, text, text),
  public.ponto_cego_resubmit_partner(),
  public.ponto_cego_list_public_catalog(),
  public.ponto_cego_redeem_offer(uuid, text),
  public.ponto_cego_validate_redemption_code(text),
  public.ponto_cego_refund_redemption(uuid, text),
  public.ponto_cego_get_leaderboard(),
  public.ponto_cego_get_my_wallet()
to authenticated;

grant execute on function
  public.ponto_cego_list_public_catalog(),
  public.ponto_cego_get_leaderboard()
to anon;

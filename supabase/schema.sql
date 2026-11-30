-- BASE INICIAL DO BANCO. Revisar políticas antes de inserir dados reais.
create extension if not exists pgcrypto;
create type public.app_role as enum ('admin','operator');
create type public.report_status as enum ('draft','pending','review','approved','complementary');

create table public.organizations (
  id uuid primary key default gen_random_uuid(), name text not null, logo_url text,
  created_at timestamptz not null default now()
);
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  organization_id uuid not null references public.organizations(id),
  full_name text not null, role public.app_role not null default 'operator',
  active boolean not null default true, created_at timestamptz not null default now()
);
create table public.occurrences (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  code text unique, title text not null, municipality text not null, state char(2) not null,
  status text not null default 'active', created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create table public.zones (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  occurrence_id uuid references public.occurrences(id), name text not null,
  geojson jsonb not null, source text not null default 'drawn', active boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.zone_operators (
  zone_id uuid references public.zones(id) on delete cascade,
  operator_id uuid references public.profiles(id) on delete cascade,
  assigned_at timestamptz not null default now(), primary key(zone_id,operator_id)
);
create table public.properties (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  occurrence_id uuid not null references public.occurrences(id), definitive_code text unique,
  provisional_id text, address text, reference text, municipality text not null, state char(2) not null,
  latitude numeric(10,7), longitude numeric(10,7), created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create table public.reports (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  property_id uuid not null references public.properties(id), code text unique,
  report_type text not null default 'initial', parent_report_id uuid references public.reports(id),
  status public.report_status not null default 'draft', operator_id uuid references public.profiles(id),
  residents_count integer, residents_individual_status text not null default 'not_collected',
  general_notes text, validation jsonb not null default '{}'::jsonb,
  synced_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.report_disciplines (
  id uuid primary key default gen_random_uuid(), report_id uuid not null references public.reports(id) on delete cascade,
  discipline_name text not null, condition text not null default 'not_assessed', components jsonb not null default '[]'::jsonb,
  notes text, assessed boolean not null default false
);
create table public.residents (
  id uuid primary key default gen_random_uuid(), report_id uuid not null references public.reports(id) on delete cascade,
  full_name text, age integer, identification_ref text, notes text
);
create table public.photos (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  report_id uuid not null references public.reports(id) on delete cascade,
  discipline_id uuid references public.report_disciplines(id) on delete set null,
  storage_path text, original_filename text, latitude numeric(10,7), longitude numeric(10,7),
  captured_at timestamptz, created_at timestamptz not null default now()
);
create table public.audit_events (
  id bigint generated always as identity primary key, organization_id uuid not null references public.organizations(id),
  actor_id uuid references public.profiles(id), action text not null, entity_type text not null,
  entity_id uuid, details jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);

-- RLS ligado em todas as tabelas. As policies de organização/role devem ser implementadas
-- e testadas antes de liberar acesso via frontend. Sem policies, acessos de usuário ficam negados.
alter table public.organizations enable row level security;
alter table public.profiles enable row level security;
alter table public.occurrences enable row level security;
alter table public.zones enable row level security;
alter table public.zone_operators enable row level security;
alter table public.properties enable row level security;
alter table public.reports enable row level security;
alter table public.report_disciplines enable row level security;
alter table public.residents enable row level security;
alter table public.photos enable row level security;
alter table public.audit_events enable row level security;

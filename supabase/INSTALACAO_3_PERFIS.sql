-- Reconstruir_CREA-RS | INSTALADOR CONSOLIDADO | 3 PERFIS
-- Execute este arquivo inteiro no Supabase SQL Editor, em projeto de teste primeiro.
-- Cria/atualiza estrutura, funções e políticas de segurança.
-- O usuário Auth precisa ser criado no painel Supabase antes de vinculá-lo ao perfil developer.

create extension if not exists pgcrypto;

-- Tipo de status dos laudos (mantido como enum).
do $$ begin
  create type public.report_status as enum ('draft','pending','review','approved','complementary');
exception when duplicate_object then null; end $$;

-- BASE INICIAL DO BANCO. Revisar políticas antes de inserir dados reais.
create extension if not exists pgcrypto;
create type public.report_status as enum ('draft','pending','review','approved','complementary');

create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(), name text not null, logo_url text,
  created_at timestamptz not null default now()
);
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  organization_id uuid not null references public.organizations(id),
  full_name text not null, role text not null default 'operator' check (role in ('developer','admin','operator')),
  active boolean not null default true, created_at timestamptz not null default now()
);
create table if not exists public.occurrences (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  code text unique, title text not null, municipality text not null, state char(2) not null,
  status text not null default 'active', created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.zones (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  occurrence_id uuid references public.occurrences(id), name text not null,
  geojson jsonb not null, source text not null default 'drawn', active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.zone_operators (
  zone_id uuid references public.zones(id) on delete cascade,
  operator_id uuid references public.profiles(id) on delete cascade,
  assigned_at timestamptz not null default now(), primary key(zone_id,operator_id)
);
create table if not exists public.properties (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  occurrence_id uuid not null references public.occurrences(id), definitive_code text unique,
  provisional_id text, address text, reference text, municipality text not null, state char(2) not null,
  latitude numeric(10,7), longitude numeric(10,7), created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  property_id uuid not null references public.properties(id), code text unique,
  report_type text not null default 'initial', parent_report_id uuid references public.reports(id),
  status public.report_status not null default 'draft', operator_id uuid references public.profiles(id),
  residents_count integer, residents_individual_status text not null default 'not_collected',
  general_notes text, validation jsonb not null default '{}'::jsonb,
  synced_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.report_disciplines (
  id uuid primary key default gen_random_uuid(), report_id uuid not null references public.reports(id) on delete cascade,
  discipline_name text not null, condition text not null default 'not_assessed', components jsonb not null default '[]'::jsonb,
  notes text, assessed boolean not null default false
);
create table if not exists public.residents (
  id uuid primary key default gen_random_uuid(), report_id uuid not null references public.reports(id) on delete cascade,
  full_name text, age integer, identification_ref text, notes text
);
create table if not exists public.photos (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
  report_id uuid not null references public.reports(id) on delete cascade,
  discipline_id uuid references public.report_disciplines(id) on delete set null,
  storage_path text, original_filename text, latitude numeric(10,7), longitude numeric(10,7),
  captured_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.audit_events (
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

-- Migração compatível com a versão antiga: role enum ('admin','operator') -> texto com 3 perfis.
do $$
declare t text;
begin
  select data_type into t from information_schema.columns
   where table_schema='public' and table_name='profiles' and column_name='role';
  if t='USER-DEFINED' then
    alter table public.profiles alter column role drop default;
    alter table public.profiles alter column role type text using role::text;
    alter table public.profiles alter column role set default 'operator';
  end if;
end $$;
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check check (role in ('developer','admin','operator'));

-- Reconstruir_CREA-RS | backend inicial seguro para Supabase/Postgres
-- Executar UMA vez após supabase/schema.sql. Revise antes de dados institucionais.
create table if not exists public.occurrence_operators (
  occurrence_id uuid not null references public.occurrences(id) on delete cascade,
  operator_id uuid not null references public.profiles(id) on delete cascade,
  assigned_at timestamptz not null default now(),
  primary key (occurrence_id, operator_id)
);
create table if not exists public.code_counters (
  organization_id uuid not null references public.organizations(id) on delete cascade,
  code_year integer not null,
  code_kind text not null check (code_kind in ('property','report','occurrence')),
  last_value bigint not null default 0,
  primary key (organization_id, code_year, code_kind)
);
create index if not exists properties_occurrence_idx on public.properties(occurrence_id);
create index if not exists reports_property_idx on public.reports(property_id);
create index if not exists reports_operator_idx on public.reports(operator_id);
create index if not exists zones_occurrence_idx on public.zones(occurrence_id);

create or replace function public.current_profile()
returns public.profiles language sql stable security definer
set search_path = public
as $$ select p from public.profiles p where p.id = auth.uid() and p.active = true limit 1 $$;

create or replace function public.is_org_admin(org uuid)
returns boolean language sql stable security definer
set search_path = public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active and p.role='admin' and p.organization_id=org) $$;

create or replace function public.has_occurrence_access(occ uuid)
returns boolean language sql stable security definer
set search_path = public
as $$
 select exists (
  select 1 from public.occurrences o join public.profiles p on p.organization_id=o.organization_id
  where o.id=occ and p.id=auth.uid() and p.active
  and (p.role='admin' or exists(select 1 from public.occurrence_operators oo where oo.occurrence_id=o.id and oo.operator_id=p.id)
       or exists(select 1 from public.zones z join public.zone_operators zo on zo.zone_id=z.id where z.occurrence_id=o.id and zo.operator_id=p.id))
)
$$;

-- IDs definitivos atribuídos no banco; nunca confiar em contador do navegador.
create or replace function public.next_code(org uuid, kind text, prefix text)
returns text language plpgsql security definer set search_path=public
as $$
declare y integer := extract(year from now() at time zone 'America/Sao_Paulo')::integer; n bigint;
begin
 insert into public.code_counters(organization_id,code_year,code_kind,last_value)
 values(org,y,kind,1)
 on conflict(organization_id,code_year,code_kind)
 do update set last_value=public.code_counters.last_value+1
 returning last_value into n;
 return prefix||'-'||y||'-'||lpad(n::text,7,'0');
end $$;

-- Sincronização explícita e atômica. Um erro em qualquer registro cancela o lote inteiro.
create or replace function public.sync_inspections(payload jsonb)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare
 p public.profiles; item jsonb; occ_id uuid; prop_id uuid; rep_id uuid;
 occ_title text; city text; uf text; addr text; local_id text;
 pcode text; rcode text; approval public.report_status;
 existing_prop public.properties; discipline jsonb; result jsonb:='[]'::jsonb;
 lat numeric; lng numeric; is_complement boolean;
begin
 select * into p from public.profiles where id=auth.uid() and active=true;
 if p.id is null then raise exception 'Perfil inexistente ou desativado. Faça login online e contate o administrador.'; end if;
 if jsonb_typeof(payload)<>'array' then raise exception 'Formato de sincronização inválido: esperado array.'; end if;
 for item in select value from jsonb_array_elements(payload) loop
  local_id:=coalesce(item->>'localId','');
  occ_title:=nullif(trim(item->>'occurrence'),''); city:=nullif(trim(item->>'city'),'');
  uf:=upper(coalesce(nullif(trim(item->>'state'),''),'RS')); addr:=nullif(trim(item->>'address'),'');
  lat:=nullif(item->>'lat','')::numeric; lng:=nullif(item->>'lng','')::numeric;
  if uf !~ '^[A-Z]{2}$' then uf:='RS'; end if;
  if p.role not in ('admin','developer') then
    -- Operador só sincroniza ocorrências atribuídas. Não cria ocorrência por texto livre.
    select o.id into occ_id from public.occurrences o
    join public.occurrence_operators oo on oo.occurrence_id=o.id and oo.operator_id=p.id
    where o.organization_id=p.organization_id and o.status='active'
      and lower(trim(o.title))=lower(trim(occ_title)) and lower(trim(o.municipality))=lower(trim(city))
    order by o.created_at desc limit 1;
    if occ_id is null then raise exception 'Ocorrência "%" não atribuída/ativa para este operador. Selecione a ocorrência oficial no sistema.',occ_title; end if;
  else
    select o.id into occ_id from public.occurrences o where o.organization_id=p.organization_id
      and lower(trim(o.title))=lower(trim(occ_title)) and lower(trim(o.municipality))=lower(trim(city)) and o.status='active'
      order by o.created_at desc limit 1;
    if occ_id is null then
      insert into public.occurrences(organization_id,code,title,municipality,state,status,created_by)
      values(p.organization_id,public.next_code(p.organization_id,'occurrence','OC'),occ_title,city,uf,'active',p.id)
      returning id into occ_id;
    end if;
  end if;

  -- Verificação heurística no servidor: mesmo endereço ou coordenadas próximas (~20m).
  select * into existing_prop from public.properties pr where pr.organization_id=p.organization_id and pr.occurrence_id=occ_id
   and ((addr is not null and lower(trim(coalesce(pr.address,'')))=lower(trim(addr)))
     or (lat is not null and lng is not null and pr.latitude is not null and pr.longitude is not null
       and (111320*sqrt(power((pr.latitude-lat)::float,2)+power((pr.longitude-lng)::float*cos(radians(lat::float)),2)))<20))
   order by pr.created_at desc limit 1;
  is_complement:=coalesce((item->>'complementary')::boolean,false);
  if existing_prop.id is not null and not is_complement then
    result:=result||jsonb_build_array(jsonb_build_object('localId',local_id,'result','possible_duplicate','propertyId',existing_prop.id,'propertyCode',existing_prop.definitive_code,'message','Imóvel já registrado nesta ocorrência. Escolha complementar ou revise o cadastro.'));
    continue;
  end if;
  if existing_prop.id is null then
   pcode:=public.next_code(p.organization_id,'property','IM');
   insert into public.properties(organization_id,occurrence_id,definitive_code,provisional_id,address,reference,municipality,state,latitude,longitude,created_by)
   values(p.organization_id,occ_id,pcode,local_id,addr,nullif(item->>'reference',''),city,uf,lat,lng,p.id)
   returning id into prop_id;
  else prop_id:=existing_prop.id; pcode:=existing_prop.definitive_code; end if;

  approval:='approved';
  if occ_title is null or city is null or addr is null or jsonb_array_length(coalesce(item->'disciplines','[]'::jsonb))=0 then approval:='pending'; end if;
  if lat is null or lng is null then approval:='pending'; end if;
  rcode:=public.next_code(p.organization_id,'report','LA');
  insert into public.reports(organization_id,property_id,code,report_type,parent_report_id,status,operator_id,residents_count,residents_individual_status,general_notes,validation,synced_at)
  values(p.organization_id,prop_id,rcode,case when is_complement then 'complementary' else 'initial' end,
    nullif(item->>'parentReportId','')::uuid,approval,p.id,nullif(item->>'residentsCount','')::integer,
    coalesce(nullif(item->>'residentsText',''),'not_collected'),item->>'generalNotes',
    jsonb_build_object('automatic','true','localId',local_id,'validatedAt',now()),now()) returning id into rep_id;
  for discipline in select value from jsonb_array_elements(coalesce(item->'disciplines','[]'::jsonb)) loop
   insert into public.report_disciplines(report_id,discipline_name,condition,components,notes,assessed)
   values(rep_id,coalesce(discipline->>'discipline','Outro'),coalesce(discipline->>'condition','not_assessed'),coalesce(discipline->'components','[]'::jsonb),discipline->>'notes',true);
  end loop;
  insert into public.audit_events(organization_id,actor_id,action,entity_type,entity_id,details)
  values(p.organization_id,p.id,'sync_create','report',rep_id,jsonb_build_object('localId',local_id,'code',rcode,'status',approval));
  result:=result||jsonb_build_array(jsonb_build_object('localId',local_id,'result','synced','reportId',rep_id,'reportCode',rcode,'propertyId',prop_id,'propertyCode',pcode,'status',approval));
 end loop;
 return jsonb_build_object('success',true,'results',result,'syncedAt',now());
end $$;


-- Campos de controle para arquivamento e exclusão lógica de laudos.
alter table public.reports add column if not exists archived_at timestamptz;
alter table public.reports add column if not exists archived_by uuid references public.profiles(id);
alter table public.reports add column if not exists archive_reason text;
alter table public.reports add column if not exists deleted_at timestamptz;
alter table public.reports add column if not exists deleted_by uuid references public.profiles(id);
alter table public.reports add column if not exists delete_reason text;

-- Funções de autorização: developer tem controle global; admin fica limitado à organização.
create or replace function public.is_org_admin(org uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active and p.organization_id=org and p.role in ('admin','developer')) $$;

create or replace function public.is_developer()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.active and p.role='developer') $$;

create or replace function public.has_occurrence_access(occ uuid)
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(select 1 from public.occurrences o join public.profiles p on p.organization_id=o.organization_id
 where o.id=occ and p.id=auth.uid() and p.active and (p.role in ('admin','developer')
 or exists(select 1 from public.occurrence_operators oo where oo.occurrence_id=o.id and oo.operator_id=p.id)
 or exists(select 1 from public.zones z join public.zone_operators zo on zo.zone_id=z.id where z.occurrence_id=o.id and zo.operator_id=p.id)))
$$;

-- Remove policies anteriores para que a instalação possa ser repetida sem erro de policy existente.
do $$ declare r record; begin
 for r in select schemaname,tablename,policyname from pg_policies where schemaname='public' loop
  execute format('drop policy if exists %I on %I.%I',r.policyname,r.schemaname,r.tablename);
 end loop; end $$;

alter table public.occurrence_operators enable row level security;
alter table public.code_counters enable row level security;

-- RLS para os três perfis.
create policy organizations_select on public.organizations for select using (public.is_org_admin(id) or exists(select 1 from public.profiles p where p.id=auth.uid() and p.active and p.organization_id=id));
create policy organizations_developer_all on public.organizations for all using (public.is_developer()) with check (public.is_developer());

create policy profiles_select on public.profiles for select using (id=auth.uid() or public.is_org_admin(organization_id));
create policy profiles_developer_all on public.profiles for all using (public.is_developer()) with check (public.is_developer());
create policy profiles_admin_insert_update on public.profiles for insert with check (public.is_org_admin(organization_id) and role in ('admin','operator'));
create policy profiles_admin_update on public.profiles for update using (public.is_org_admin(organization_id) and role in ('admin','operator')) with check (public.is_org_admin(organization_id) and role in ('admin','operator'));

create policy occurrences_select on public.occurrences for select using (public.is_org_admin(organization_id) or public.has_occurrence_access(id));
create policy occurrences_admin_write on public.occurrences for all using (public.is_org_admin(organization_id)) with check (public.is_org_admin(organization_id));
create policy zones_select on public.zones for select using (public.is_org_admin(organization_id) or (occurrence_id is not null and public.has_occurrence_access(occurrence_id)));
create policy zones_admin_write on public.zones for all using (public.is_org_admin(organization_id)) with check (public.is_org_admin(organization_id));
create policy zone_operators_select on public.zone_operators for select using (operator_id=auth.uid() or exists(select 1 from public.zones z where z.id=zone_id and public.is_org_admin(z.organization_id)));
create policy zone_operators_admin_write on public.zone_operators for all using (exists(select 1 from public.zones z where z.id=zone_id and public.is_org_admin(z.organization_id))) with check (exists(select 1 from public.zones z where z.id=zone_id and public.is_org_admin(z.organization_id)));
create policy occurrence_operators_select on public.occurrence_operators for select using (operator_id=auth.uid() or exists(select 1 from public.occurrences o where o.id=occurrence_id and public.is_org_admin(o.organization_id)));
create policy occurrence_operators_admin_write on public.occurrence_operators for all using (exists(select 1 from public.occurrences o where o.id=occurrence_id and public.is_org_admin(o.organization_id))) with check (exists(select 1 from public.occurrences o where o.id=occurrence_id and public.is_org_admin(o.organization_id)));
create policy properties_select on public.properties for select using (public.is_org_admin(organization_id) or public.has_occurrence_access(occurrence_id));
create policy properties_admin_write on public.properties for all using (public.is_org_admin(organization_id)) with check (public.is_org_admin(organization_id));
create policy reports_select on public.reports for select using (public.is_org_admin(organization_id) or operator_id=auth.uid() or exists(select 1 from public.properties pr where pr.id=property_id and public.has_occurrence_access(pr.occurrence_id)));
create policy reports_admin_update on public.reports for update using (public.is_org_admin(organization_id)) with check (public.is_org_admin(organization_id));
create policy reports_operator_update on public.reports for update using (operator_id=auth.uid() and status in ('draft','pending','review') and archived_at is null and deleted_at is null) with check (operator_id=auth.uid() and archived_at is null);
create policy reports_developer_delete on public.reports for delete using (public.is_developer());
create policy reports_operator_soft_delete on public.reports for update using (operator_id=auth.uid() and status in ('draft','pending','review') and archived_at is null and deleted_at is null) with check (operator_id=auth.uid() and deleted_at is not null and deleted_by=auth.uid() and nullif(trim(delete_reason),'') is not null);

create policy disciplines_select on public.report_disciplines for select using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or r.operator_id=auth.uid() or exists(select 1 from public.properties pr where pr.id=r.property_id and public.has_occurrence_access(pr.occurrence_id)))));
create policy disciplines_write on public.report_disciplines for all using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null)))) with check (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null))));
create policy residents_select on public.residents for select using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or r.operator_id=auth.uid())));
create policy residents_write on public.residents for all using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null)))) with check (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null))));
create policy photos_select on public.photos for select using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or r.operator_id=auth.uid())));
create policy photos_write on public.photos for all using (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null)))) with check (exists(select 1 from public.reports r where r.id=report_id and (public.is_org_admin(r.organization_id) or (r.operator_id=auth.uid() and r.status in ('draft','pending','review') and r.archived_at is null and r.deleted_at is null))));
create policy audit_developer_admin_read on public.audit_events for select using (public.is_org_admin(organization_id));
create policy audit_developer_insert on public.audit_events for insert with check (public.is_developer() or actor_id=auth.uid());

-- Somente desenvolvedor pode excluir fisicamente usuários/perfis e entidades centrais.
create policy properties_developer_delete on public.properties for delete using (public.is_developer());
create policy occurrences_developer_delete on public.occurrences for delete using (public.is_developer());
create policy profiles_developer_delete on public.profiles for delete using (public.is_developer());

-- Segurança da RPC de sincronização.
revoke all on function public.sync_inspections(jsonb) from public;
grant execute on function public.sync_inspections(jsonb) to authenticated;

-- IMPORTANTE: Auth user precisa ser criado em Authentication > Users. Depois execute o bloco de bootstrap indicado no README.

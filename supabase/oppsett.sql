-- Tabellene ligger i et eget skjema som ikke er åpent utenfra. Nettsiden når bare funksjonene nederst.
create schema if not exists festdata;
create table festdata.fest (id int primary key default 1 check (id = 1), info jsonb not null, vert_nokkel text not null default gen_random_uuid()::text);
create table festdata.innlegg (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('kommer', 'tar', 'onske')),
  navn text not null, tekst text not null default '', antall int not null default 1, allergi text not null default '',
  onske uuid references festdata.innlegg on delete set null, -- ønsket som dette bidraget oppfyller
  nokkel uuid not null default gen_random_uuid(), tid timestamptz not null default clock_timestamp());
-- Varsler fra vertskapet. Fjernede varsler skjules, men beholdes her.
create table festdata.varsel (id uuid primary key default gen_random_uuid(), tekst text not null, fjernet boolean not null default false, tid timestamptz not null default clock_timestamp());
alter table festdata.varsel enable row level security;
alter table festdata.fest enable row level security;
alter table festdata.innlegg enable row level security;
revoke all on schema festdata from public;

create function public.hent_fest(p_vert text default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('info', f.info, 'vert', f.vert_nokkel is not distinct from p_vert, 'innlegg', coalesce((
    select jsonb_agg(jsonb_build_object('id', i.id, 'type', i.type, 'navn', i.navn, 'tekst', i.tekst, 'antall', i.antall, 'allergi', i.allergi, 'onske', i.onske) order by i.tid)
    from festdata.innlegg i), '[]'::jsonb), 'varsler', coalesce((
    select jsonb_agg(jsonb_build_object('id', v.id, 'tekst', v.tekst, 'tid', v.tid) order by v.tid desc) from festdata.varsel v where not v.fjernet), '[]'::jsonb))
  from festdata.fest f $$;

create function public.legg_til(p_type text, p_navn text, p_tekst text, p_allergi text default '', p_onske uuid default null, p_antall int default 1) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_ny festdata.innlegg;
begin
  -- Låsen gjør at to gjester ikke kan ta samme ønske.
  perform 1 from festdata.fest for update;
  if p_type is null or p_type not in ('kommer', 'tar', 'onske') or coalesce(trim(p_navn), '') = '' or (p_type <> 'kommer' and coalesce(trim(p_tekst), '') = '') then
    return '{"feil":"Fyll ut alle feltene."}'; end if;
  if (select count(*) from festdata.innlegg) >= 300 then return '{"feil":"Listen er full. Si fra til verten."}'; end if;
  if p_onske is not null then
    if p_type <> 'tar' or not exists (select 1 from festdata.innlegg where id = p_onske and type = 'onske') then
      return '{"feil":"Ønsket er fjernet. Last siden på nytt."}'; end if;
    if exists (select 1 from festdata.innlegg where onske = p_onske) then
      return '{"feil":"Noen andre rakk å ta dette ønsket."}'; end if;
  end if;
  insert into festdata.innlegg (type, navn, tekst, antall, allergi, onske)
    values (p_type, left(trim(p_navn), 60), left(trim(coalesce(p_tekst, '')), 120), least(greatest(coalesce(p_antall, 1), 1), 10), left(trim(coalesce(p_allergi, '')), 200), p_onske) returning * into v_ny;
  return jsonb_build_object('id', v_ny.id, 'nokkel', v_ny.nokkel);
end $$;

create function public.fjern(p_id uuid, p_nokkel text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  delete from festdata.innlegg where id = p_id and (nokkel::text = p_nokkel or p_nokkel = (select vert_nokkel from festdata.fest));
  if not found then return '{"feil":"Dette er allerede fjernet, eller det er ikke ditt."}'; end if;
  return '{"ok":true}';
end $$;

-- Gjesten endrer sin egen påmelding. Uten p_allergi beholdes allergien.
create function public.endre(p_id uuid, p_nokkel text, p_navn text, p_antall int, p_allergi text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(trim(p_navn), '') = '' then return '{"feil":"Fyll ut alle feltene."}'; end if;
  update festdata.innlegg set navn = left(trim(p_navn), 60), antall = least(greatest(coalesce(p_antall, 1), 1), 10),
    allergi = coalesce(left(trim(p_allergi), 200), allergi)
    where id = p_id and type = 'kommer' and (nokkel::text = p_nokkel or p_nokkel = (select vert_nokkel from festdata.fest));
  if not found then return '{"feil":"Påmeldingen er fjernet, eller den er ikke din."}'; end if;
  return '{"ok":true}';
end $$;

create function public.legg_ut_varsel(p_vert text, p_tekst text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from festdata.fest where vert_nokkel = p_vert) then return '{"feil":"Bare vertskapet kan legge ut varsler."}'; end if;
  if coalesce(trim(p_tekst), '') = '' then return '{"feil":"Skriv noe først."}'; end if;
  insert into festdata.varsel (tekst) values (left(trim(p_tekst), 500));
  return '{"ok":true}';
end $$;

create function public.fjern_varsel(p_vert text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  update festdata.varsel set fjernet = true where id = p_id and exists (select 1 from festdata.fest where vert_nokkel = p_vert);
  if not found then return '{"feil":"Varselet finnes ikke, eller du er ikke vert."}'; end if;
  return '{"ok":true}';
end $$;

revoke execute on function public.hent_fest, public.legg_til, public.fjern, public.endre, public.legg_ut_varsel, public.fjern_varsel from public;
grant execute on function public.hent_fest, public.legg_til, public.fjern, public.endre, public.legg_ut_varsel, public.fjern_varsel to anon;

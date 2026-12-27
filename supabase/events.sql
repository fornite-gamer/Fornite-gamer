-- Fortnite Gamer : événements et tournois avec inscriptions modérées
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Nécessite les rôles, les bannissements et le journal du serveur déjà installés.

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 100),
  event_type text not null default 'tournoi' check (event_type in ('tournoi', 'partie', 'concours')),
  description text not null check (char_length(trim(description)) between 10 and 2000),
  starts_at timestamptz not null,
  ends_at timestamptz,
  mode text not null default 'solo' check (mode in ('solo', 'duo', 'trio', 'escouade', 'tous')),
  max_players integer check (max_players is null or max_players between 2 and 10000),
  prize text check (prize is null or char_length(trim(prize)) between 2 and 200),
  rules text check (rules is null or char_length(trim(rules)) between 5 and 2000),
  registration_open boolean not null default true,
  published boolean not null default true,
  pinned boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  check (ends_at is null or ends_at > starts_at)
);

create table if not exists public.event_registrations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  email text check (email is null or (char_length(email) between 5 and 120 and position('@' in email) > 1)),
  platform text not null default 'autre' check (platform in ('playstation', 'xbox', 'nintendo', 'pc', 'mobile', 'autre')),
  teammate_pseudo text check (teammate_pseudo is null or char_length(trim(teammate_pseudo)) between 2 and 40),
  message text check (message is null or char_length(trim(message)) between 2 and 500),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

create index if not exists events_starts_at_idx on public.events (starts_at);
create index if not exists event_registrations_event_idx on public.event_registrations (event_id, status, created_at);

alter table public.events enable row level security;
alter table public.event_registrations enable row level security;

revoke all on table public.events from anon, authenticated;
revoke all on table public.event_registrations from anon, authenticated;
grant select on table public.events to anon;
grant select, insert, update, delete on table public.events to authenticated;
grant insert on table public.event_registrations to anon, authenticated;
grant select, update, delete on table public.event_registrations to authenticated;

create or replace function public.event_accepts_registrations(check_event_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.events e
    where e.id = check_event_id
      and e.published
      and e.registration_open
      and e.starts_at > now()
      and (
        e.max_players is null
        or (
          select count(*)
          from public.event_registrations r
          where r.event_id = e.id and r.status = 'approved'
        ) < e.max_players
      )
  );
$$;

create or replace function public.event_approved_count(check_event_id uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::integer
  from public.event_registrations
  where event_id = check_event_id and status = 'approved';
$$;

revoke all on function public.event_accepts_registrations(uuid) from public;
revoke all on function public.event_approved_count(uuid) from public;
grant execute on function public.event_accepts_registrations(uuid) to anon, authenticated;
grant execute on function public.event_approved_count(uuid) to anon, authenticated;

drop policy if exists "Published events are public" on public.events;
create policy "Published events are public"
on public.events
for select
to anon, authenticated
using (published = true);

drop policy if exists "Team can manage events" on public.events;
create policy "Team can manage events"
on public.events
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Public can register for open events" on public.event_registrations;
create policy "Public can register for open events"
on public.event_registrations
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and public.event_accepts_registrations(event_id)
  and not public.is_banned(pseudo, email)
);

drop policy if exists "Team can manage event registrations" on public.event_registrations;
create policy "Team can manage event registrations"
on public.event_registrations
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop trigger if exists event_registrations_set_submitter_ip on public.event_registrations;
create trigger event_registrations_set_submitter_ip
before insert on public.event_registrations
for each row execute function public.set_submitter_ip();

create or replace function public.log_event_activity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  row_data jsonb;
  old_data jsonb;
  event_direction text := 'action';
  event_name text;
  event_title text;
  event_details text;
  member_name text;
  team_name text;
  team_role text;
  event_ip inet;
  linked_event_title text;
begin
  if tg_op = 'DELETE' then
    row_data := to_jsonb(old);
  else
    row_data := to_jsonb(new);
  end if;
  if tg_op = 'UPDATE' then
    old_data := to_jsonb(old);
  end if;

  select display_name, role into team_name, team_role
  from public.profiles where id = auth.uid();

  begin
    event_ip := nullif(row_data ->> 'submitter_ip', '')::inet;
  exception when others then
    event_ip := null;
  end;
  if event_ip is null then
    event_ip := public.current_client_ip();
  end if;

  if tg_table_name = 'events' then
    member_name := coalesce(team_name, 'Équipe');
    if tg_op = 'INSERT' then
      event_direction := 'sortie';
      event_name := 'evenement_cree';
      event_title := case when coalesce((row_data ->> 'published')::boolean, false)
        then '🏆 Événement publié' else '📝 Événement enregistré en brouillon' end;
    elsif tg_op = 'UPDATE' then
      event_direction := 'sortie';
      event_name := 'evenement_modifie';
      if coalesce(old_data ->> 'published', '') <> coalesce(row_data ->> 'published', '') then
        event_title := case when coalesce((row_data ->> 'published')::boolean, false)
          then '🏆 Événement publié' else '🙈 Événement masqué' end;
      elsif coalesce(old_data ->> 'registration_open', '') <> coalesce(row_data ->> 'registration_open', '') then
        event_title := case when coalesce((row_data ->> 'registration_open')::boolean, false)
          then '✅ Inscriptions ouvertes' else '🔒 Inscriptions fermées' end;
      elsif coalesce(old_data ->> 'pinned', '') <> coalesce(row_data ->> 'pinned', '') then
        event_title := case when coalesce((row_data ->> 'pinned')::boolean, false)
          then '📌 Événement épinglé' else '📌 Événement désépinglé' end;
      else
        event_title := '🏆 Événement modifié';
      end if;
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'evenement_supprime';
      event_title := '🗑️ Événement supprimé du serveur';
    end if;
    event_details := coalesce(row_data ->> 'title', 'Événement sans titre');

  elsif tg_table_name = 'event_registrations' then
    member_name := nullif(row_data ->> 'pseudo', '');
    select title into linked_event_title
    from public.events
    where id = nullif(row_data ->> 'event_id', '')::uuid;
    event_details := coalesce(linked_event_title, 'Événement');
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'inscription_evenement_recue';
      event_title := '🏆 Inscription à un événement reçue';
      event_details := event_details || ' • En attente de modération';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'action';
      if row_data ->> 'status' = 'approved' then
        event_name := 'inscription_evenement_approuvee';
        event_title := '✅ Inscription à un événement approuvée';
      else
        event_name := 'inscription_evenement_refusee';
        event_title := '❌ Inscription à un événement refusée';
      end if;
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'inscription_evenement_supprimee';
      event_title := '🗑️ Inscription supprimée du serveur';
    else
      return new;
    end if;
  else
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  insert into public.activity_log (
    direction, event_type, title, details, actor_name, actor_role,
    ip_address, source_table, source_id
  ) values (
    event_direction, event_name, event_title, event_details,
    coalesce(team_name, member_name),
    coalesce(team_role, case when tg_op = 'INSERT' and tg_table_name = 'event_registrations' then 'membre' else 'équipe' end),
    event_ip, tg_table_name, nullif(row_data ->> 'id', '')::uuid
  );

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

revoke all on function public.log_event_activity() from public;

drop trigger if exists activity_log_events on public.events;
create trigger activity_log_events
after insert or update or delete on public.events
for each row execute function public.log_event_activity();

drop trigger if exists activity_log_event_registrations on public.event_registrations;
create trigger activity_log_event_registrations
after insert or update or delete on public.event_registrations
for each row execute function public.log_event_activity();

select 'Événements prêts' as resultat;

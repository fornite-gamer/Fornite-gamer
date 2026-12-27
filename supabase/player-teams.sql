-- Fortnite Gamer : teams de joueurs avec modération
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Nécessite les rôles, les bannissements et le journal du serveur déjà installés.

create table if not exists public.player_teams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 60),
  captain_pseudo text not null check (char_length(trim(captain_pseudo)) between 2 and 40),
  captain_email text check (captain_email is null or (char_length(captain_email) between 5 and 120 and position('@' in captain_email) > 1)),
  mode text not null default 'escouade' check (mode in ('duo', 'trio', 'escouade', 'tous')),
  platform text not null default 'toutes' check (platform in ('toutes', 'playstation', 'xbox', 'nintendo', 'pc', 'mobile', 'autre')),
  max_players integer not null default 4 check (max_players between 2 and 100),
  availability text not null check (char_length(trim(availability)) between 3 and 120),
  description text not null check (char_length(trim(description)) between 10 and 800),
  recruiting boolean not null default true,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

create table if not exists public.player_team_requests (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.player_teams(id) on delete cascade,
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  email text check (email is null or (char_length(email) between 5 and 120 and position('@' in email) > 1)),
  platform text not null default 'autre' check (platform in ('playstation', 'xbox', 'nintendo', 'pc', 'mobile', 'autre')),
  level integer check (level is null or level between 1 and 10000),
  message text check (message is null or char_length(trim(message)) between 2 and 500),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

create unique index if not exists player_teams_active_name_idx
on public.player_teams (lower(trim(name)))
where status in ('pending', 'approved');

create unique index if not exists player_team_requests_active_pseudo_idx
on public.player_team_requests (team_id, lower(trim(pseudo)))
where status in ('pending', 'approved');

create index if not exists player_teams_status_idx on public.player_teams (status, recruiting, created_at desc);
create index if not exists player_team_requests_team_idx on public.player_team_requests (team_id, status, created_at);

alter table public.player_teams enable row level security;
alter table public.player_team_requests enable row level security;

revoke all on table public.player_teams from anon, authenticated;
revoke all on table public.player_team_requests from anon, authenticated;

grant select (id, name, captain_pseudo, mode, platform, max_players, availability, description, recruiting, status, created_at)
on table public.player_teams to anon;
grant insert on table public.player_teams to anon, authenticated;
grant select, insert, update, delete on table public.player_teams to authenticated;

grant select (id, team_id, pseudo, status, created_at)
on table public.player_team_requests to anon;
grant insert on table public.player_team_requests to anon, authenticated;
grant select, insert, update, delete on table public.player_team_requests to authenticated;

create or replace function public.player_team_member_count(check_team_id uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select 1 + count(*)::integer
  from public.player_team_requests
  where team_id = check_team_id and status = 'approved';
$$;

create or replace function public.player_team_accepts_requests(check_team_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.player_teams t
    where t.id = check_team_id
      and t.status = 'approved'
      and t.recruiting
      and public.player_team_member_count(t.id) < t.max_players
  );
$$;

revoke all on function public.player_team_member_count(uuid) from public;
revoke all on function public.player_team_accepts_requests(uuid) from public;
grant execute on function public.player_team_member_count(uuid) to anon, authenticated;
grant execute on function public.player_team_accepts_requests(uuid) to anon, authenticated;

drop policy if exists "Approved player teams are public" on public.player_teams;
create policy "Approved player teams are public"
on public.player_teams
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Public can propose player teams" on public.player_teams;
create policy "Public can propose player teams"
on public.player_teams
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(captain_pseudo, captain_email)
);

drop policy if exists "Team can manage player teams" on public.player_teams;
create policy "Team can manage player teams"
on public.player_teams
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Approved player team members are public" on public.player_team_requests;
create policy "Approved player team members are public"
on public.player_team_requests
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Public can request to join player teams" on public.player_team_requests;
create policy "Public can request to join player teams"
on public.player_team_requests
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and public.player_team_accepts_requests(team_id)
  and not public.is_banned(pseudo, email)
);

drop policy if exists "Team can manage player team requests" on public.player_team_requests;
create policy "Team can manage player team requests"
on public.player_team_requests
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop trigger if exists player_teams_set_submitter_ip on public.player_teams;
create trigger player_teams_set_submitter_ip
before insert on public.player_teams
for each row execute function public.set_submitter_ip();

drop trigger if exists player_team_requests_set_submitter_ip on public.player_team_requests;
create trigger player_team_requests_set_submitter_ip
before insert on public.player_team_requests
for each row execute function public.set_submitter_ip();

create or replace function public.check_player_team_capacity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  team_max integer;
begin
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status <> 'approved') then
    select max_players into team_max
    from public.player_teams
    where id = new.team_id
    for update;

    if team_max is null then
      raise exception 'Team introuvable';
    end if;

    if public.player_team_member_count(new.team_id) >= team_max then
      raise exception 'Cette team est complète';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.check_player_team_capacity() from public;

drop trigger if exists player_team_requests_capacity on public.player_team_requests;
create trigger player_team_requests_capacity
before insert or update of status on public.player_team_requests
for each row execute function public.check_player_team_capacity();

create or replace function public.log_player_team_activity()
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
  linked_team_name text;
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

  if tg_table_name = 'player_teams' then
    member_name := nullif(row_data ->> 'captain_pseudo', '');
    event_details := coalesce(row_data ->> 'name', 'Team sans nom');
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'team_joueurs_recue';
      event_title := '🤝 Nouvelle team de joueurs reçue';
      event_details := event_details || ' • En attente de modération';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'action';
      if row_data ->> 'status' = 'approved' then
        event_name := 'team_joueurs_approuvee';
        event_title := '✅ Team de joueurs approuvée';
      else
        event_name := 'team_joueurs_refusee';
        event_title := '❌ Team de joueurs refusée ou masquée';
      end if;
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'recruiting', '') <> coalesce(row_data ->> 'recruiting', '') then
      event_direction := 'action';
      event_name := 'team_joueurs_recrutement';
      event_title := case when coalesce((row_data ->> 'recruiting')::boolean, false)
        then '✅ Recrutement de team ouvert' else '🔒 Recrutement de team fermé' end;
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'team_joueurs_supprimee';
      event_title := '🗑️ Team de joueurs supprimée du serveur';
    else
      return new;
    end if;

  elsif tg_table_name = 'player_team_requests' then
    member_name := nullif(row_data ->> 'pseudo', '');
    select name into linked_team_name
    from public.player_teams
    where id = nullif(row_data ->> 'team_id', '')::uuid;
    event_details := coalesce(linked_team_name, 'Team de joueurs');
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'demande_team_recue';
      event_title := '🎮 Demande pour rejoindre une team reçue';
      event_details := event_details || ' • En attente de modération';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'action';
      if row_data ->> 'status' = 'approved' then
        event_name := 'demande_team_approuvee';
        event_title := '✅ Joueur ajouté à une team';
      else
        event_name := 'demande_team_refusee';
        event_title := '❌ Demande de team refusée ou joueur retiré';
      end if;
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'demande_team_supprimee';
      event_title := '🗑️ Demande de team supprimée du serveur';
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
    coalesce(team_role, case when tg_op = 'INSERT' then 'membre' else 'équipe' end),
    event_ip, tg_table_name, nullif(row_data ->> 'id', '')::uuid
  );

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

revoke all on function public.log_player_team_activity() from public;

drop trigger if exists activity_log_player_teams on public.player_teams;
create trigger activity_log_player_teams
after insert or update or delete on public.player_teams
for each row execute function public.log_player_team_activity();

drop trigger if exists activity_log_player_team_requests on public.player_team_requests;
create trigger activity_log_player_team_requests
after insert or update or delete on public.player_team_requests
for each row execute function public.log_player_team_activity();

select 'Teams de joueurs prêtes' as resultat;

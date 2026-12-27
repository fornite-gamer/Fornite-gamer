-- Fortnite Gamer : membres gratuits avec modération
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Nécessite les rôles, les bannissements et le journal du serveur déjà installés.

create table if not exists public.free_members (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  email text not null check (char_length(email) between 5 and 120 and position('@' in email) > 1),
  platform text not null default 'autre' check (platform in ('playstation', 'xbox', 'nintendo', 'pc', 'mobile', 'autre')),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

create unique index if not exists free_members_active_pseudo_idx
on public.free_members (lower(trim(pseudo)))
where status in ('pending', 'approved');

create unique index if not exists free_members_active_email_idx
on public.free_members (lower(trim(email)))
where status in ('pending', 'approved');

create index if not exists free_members_status_idx
on public.free_members (status, created_at desc);

alter table public.free_members enable row level security;

revoke all on table public.free_members from anon, authenticated;

grant select (id, pseudo, platform, status, created_at)
on table public.free_members to anon;
grant insert on table public.free_members to anon, authenticated;
grant select, insert, update, delete on table public.free_members to authenticated;

drop policy if exists "Approved free members are public" on public.free_members;
create policy "Approved free members are public"
on public.free_members
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Public can register as free members" on public.free_members;
create policy "Public can register as free members"
on public.free_members
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, email)
);

drop policy if exists "Team can manage free members" on public.free_members;
create policy "Team can manage free members"
on public.free_members
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop trigger if exists free_members_set_submitter_ip on public.free_members;
create trigger free_members_set_submitter_ip
before insert on public.free_members
for each row execute function public.set_submitter_ip();

create or replace function public.log_free_member_activity()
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
  member_name text;
  team_name text;
  team_role text;
  event_ip inet;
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

  member_name := nullif(row_data ->> 'pseudo', '');

  begin
    event_ip := nullif(row_data ->> 'submitter_ip', '')::inet;
  exception when others then
    event_ip := null;
  end;
  if event_ip is null then
    event_ip := public.current_client_ip();
  end if;

  if tg_op = 'INSERT' then
    event_direction := 'entree';
    event_name := 'membre_gratuit_recu';
    event_title := '🆓 Inscription gratuite reçue';
  elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
    event_direction := 'action';
    if row_data ->> 'status' = 'approved' then
      event_name := 'membre_gratuit_approuve';
      event_title := '✅ Membre gratuit approuvé';
    else
      event_name := 'membre_gratuit_refuse';
      event_title := '❌ Inscription gratuite refusée ou membre retiré';
    end if;
  elsif tg_op = 'DELETE' then
    event_direction := 'sortie';
    event_name := 'membre_gratuit_supprime';
    event_title := '🗑️ Membre gratuit supprimé du serveur';
  else
    return new;
  end if;

  insert into public.activity_log (
    direction, event_type, title, details, actor_name, actor_role,
    ip_address, source_table, source_id
  ) values (
    event_direction, event_name, event_title,
    coalesce(member_name, 'Membre gratuit') || ' • Abonnement gratuit',
    coalesce(team_name, member_name),
    coalesce(team_role, case when tg_op = 'INSERT' then 'membre' else 'équipe' end),
    event_ip, tg_table_name, nullif(row_data ->> 'id', '')::uuid
  );

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

revoke all on function public.log_free_member_activity() from public;

drop trigger if exists activity_log_free_members on public.free_members;
create trigger activity_log_free_members
after insert or update or delete on public.free_members
for each row execute function public.log_free_member_activity();

select 'Membres gratuits prêts' as resultat;

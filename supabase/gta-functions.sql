-- GTA 6 Gamer : séparer les fonctions GTA 6 de celles de Fortnite Gamer
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Les anciennes données restent sur Fortnite; les nouveaux envois GTA 6
-- portent site = 'gta6'. L’admin et les modérateurs restent communs.

alter table public.photo_submissions
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.community_posts
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.team_applications
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.leaderboard_entries
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.chat_messages
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.events
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.player_teams
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

alter table public.free_members
  add column if not exists site text not null default 'fortnite'
  check (site in ('fortnite', 'gta6'));

-- Permettre le même pseudo/courriel comme membre gratuit sur les deux sites.
drop index if exists public.free_members_active_pseudo_idx;
create unique index free_members_active_pseudo_idx
on public.free_members (site, lower(trim(pseudo)))
where status in ('pending', 'approved');

drop index if exists public.free_members_active_email_idx;
create unique index free_members_active_email_idx
on public.free_members (site, lower(trim(email)))
where status in ('pending', 'approved');

-- Permettre le même nom de team sur les deux sites.
drop index if exists public.player_teams_active_name_idx;
create unique index player_teams_active_name_idx
on public.player_teams (site, lower(trim(name)))
where status in ('pending', 'approved');

-- Les pages publiques filtrent ces deux tables par site.
grant select (site) on table public.player_teams to anon;
grant select (site) on table public.free_members to anon;

select 'Fonctions GTA 6 prêtes' as resultat;

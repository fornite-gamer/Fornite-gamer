-- Fortnite Gamer : identification admin / modérateur
-- À exécuter dans Supabase > SQL Editor.
-- Important : dans Supabase > Authentication > Providers > Email,
-- désactiver les inscriptions publiques. Les comptes de l'équipe seront
-- créés manuellement par l'administrateur dans Authentication > Users.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  display_name text,
  role text not null check (role in ('admin', 'moderator')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Accès API minimal : les politiques RLS ci-dessous décident ensuite
-- quelles lignes chaque compte connecté peut voir ou modifier.
grant select, insert, update, delete on public.profiles to authenticated;

create or replace function public.current_team_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid()
$$;

revoke all on function public.current_team_role() from public;
grant execute on function public.current_team_role() to authenticated;

drop policy if exists "Chacun voit son propre profil" on public.profiles;
create policy "Chacun voit son propre profil"
on public.profiles
for select
to authenticated
using (id = auth.uid());

drop policy if exists "Admin voit tous les profils" on public.profiles;
create policy "Admin voit tous les profils"
on public.profiles
for select
to authenticated
using (public.current_team_role() = 'admin');

drop policy if exists "Admin gère les profils" on public.profiles;
create policy "Admin gère les profils"
on public.profiles
for all
to authenticated
using (public.current_team_role() = 'admin')
with check (public.current_team_role() = 'admin');

-- Après avoir créé ton utilisateur dans Authentication > Users,
-- remplace les valeurs ci-dessous puis exécute seulement cet INSERT
-- pour créer le premier administrateur :
--
-- insert into public.profiles (id, email, display_name, role)
-- select id, email, 'Sylverstart', 'admin'
-- from auth.users
-- where email = 'TON_COURRIEL_ADMIN'
-- on conflict (id) do update
-- set email = excluded.email,
--     display_name = excluded.display_name,
--     role = excluded.role;
--
-- Pour un modérateur, même principe avec role = 'moderator'.

-- Fortnite Gamer : page communauté, moments de jeu écrits par tout le monde,
-- publiés seulement après approbation admin/modérateur.
-- À exécuter dans Supabase > SQL Editor, après supabase/schema.sql.

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  category text not null check (category in ('victoire', 'anecdote', 'astuce', 'creation', 'question')),
  title text not null check (char_length(trim(title)) between 3 and 80),
  message text not null check (char_length(trim(message)) between 10 and 1000),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

alter table public.community_posts enable row level security;

grant select, insert on public.community_posts to anon;
grant select, insert, update, delete on public.community_posts to authenticated;

drop policy if exists "Tout le monde écrit un moment" on public.community_posts;
create policy "Tout le monde écrit un moment"
on public.community_posts
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
);

drop policy if exists "Moments approuvés publics" on public.community_posts;
create policy "Moments approuvés publics"
on public.community_posts
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Équipe voit les moments" on public.community_posts;
create policy "Équipe voit les moments"
on public.community_posts
for select
to authenticated
using (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Équipe modère les moments" on public.community_posts;
create policy "Équipe modère les moments"
on public.community_posts
for update
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Admin supprime les moments" on public.community_posts;
create policy "Admin supprime les moments"
on public.community_posts
for delete
to authenticated
using (public.current_team_role() = 'admin');

select 'Communauté prête' as resultat;

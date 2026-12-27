-- Fortnite Gamer : actualités publiées par l’équipe
-- À exécuter une fois dans Supabase > SQL Editor > New query.

create table if not exists public.news_posts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 100),
  category text not null check (category in ('annonce', 'mise-a-jour', 'evenement', 'astuce')),
  summary text not null check (char_length(trim(summary)) between 10 and 240),
  content text not null check (char_length(trim(content)) between 20 and 5000),
  image_url text check (image_url is null or (char_length(image_url) <= 500 and image_url like 'https://%')),
  source_url text check (source_url is null or (char_length(source_url) <= 500 and source_url like 'https://%')),
  pinned boolean not null default false,
  published boolean not null default true,
  author_name text not null default 'Équipe Fortnite Gamer' check (char_length(trim(author_name)) between 2 and 60),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null
);

alter table public.news_posts enable row level security;
revoke all on table public.news_posts from anon, authenticated;
grant select on table public.news_posts to anon;
grant select, insert, update, delete on table public.news_posts to authenticated;

drop policy if exists "Published news is public" on public.news_posts;
create policy "Published news is public"
on public.news_posts
for select
to anon, authenticated
using (published = true);

drop policy if exists "Team can manage news" on public.news_posts;
create policy "Team can manage news"
on public.news_posts
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

select 'Actualités prêtes' as resultat;

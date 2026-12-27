-- Fortnite Gamer : photos de game proposées par tout le monde,
-- publiées seulement après approbation admin/modérateur.
-- À exécuter dans Supabase > SQL Editor, après supabase/schema.sql.

create table if not exists public.photo_submissions (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  title text not null check (char_length(trim(title)) between 3 and 80),
  category text not null check (category in ('moments', 'creations', 'vedette')),
  description text not null default '' check (char_length(description) <= 500),
  image_path text not null unique check (image_path like 'pending/%'),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

alter table public.photo_submissions enable row level security;

grant select, insert on public.photo_submissions to anon;
grant select, insert, update, delete on public.photo_submissions to authenticated;

drop policy if exists "Tout le monde propose une photo" on public.photo_submissions;
create policy "Tout le monde propose une photo"
on public.photo_submissions
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
);

drop policy if exists "Photos approuvées publiques" on public.photo_submissions;
create policy "Photos approuvées publiques"
on public.photo_submissions
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Équipe voit les propositions" on public.photo_submissions;
create policy "Équipe voit les propositions"
on public.photo_submissions
for select
to authenticated
using (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Équipe modère les propositions" on public.photo_submissions;
create policy "Équipe modère les propositions"
on public.photo_submissions
for update
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Admin supprime les propositions" on public.photo_submissions;
create policy "Admin supprime les propositions"
on public.photo_submissions
for delete
to authenticated
using (public.current_team_role() = 'admin');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'game-photos',
  'game-photos',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Tout le monde envoie une photo" on storage.objects;
create policy "Tout le monde envoie une photo"
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'game-photos'
  and name like 'pending/%'
);

drop policy if exists "Équipe supprime les photos refusées" on storage.objects;
create policy "Équipe supprime les photos refusées"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'game-photos'
  and public.current_team_role() in ('admin', 'moderator')
);

select 'Photos de game prêtes' as resultat;

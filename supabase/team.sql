-- Fortnite Gamer : candidatures privées pour rejoindre l’équipe
-- À exécuter une fois dans Supabase > SQL Editor > New query.

create table if not exists public.team_applications (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(pseudo) between 2 and 40),
  email text not null check (char_length(email) between 5 and 120 and position('@' in email) > 1),
  desired_role text not null check (desired_role in ('moderateur', 'aide-communaute', 'createur-contenu')),
  availability text not null check (char_length(availability) between 3 and 120),
  experience text check (experience is null or char_length(experience) <= 600),
  motivation text not null check (char_length(motivation) between 20 and 1000),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

alter table public.team_applications enable row level security;

revoke all on table public.team_applications from anon, authenticated;
grant insert on table public.team_applications to anon, authenticated;
grant select, update on table public.team_applications to authenticated;
grant delete on table public.team_applications to authenticated;

drop policy if exists "Public can submit pending team applications" on public.team_applications;
create policy "Public can submit pending team applications"
on public.team_applications
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
);

drop policy if exists "Team can read team applications" on public.team_applications;
create policy "Team can read team applications"
on public.team_applications
for select
to authenticated
using (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Team can review team applications" on public.team_applications;
create policy "Team can review team applications"
on public.team_applications
for update
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop policy if exists "Admin can delete team applications" on public.team_applications;
create policy "Admin can delete team applications"
on public.team_applications
for delete
to authenticated
using (public.current_team_role() = 'admin');

select 'Équipe prête' as resultat;

-- Fortnite Gamer : classement des joueurs avec modération
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Nécessite les scripts des rôles et des bannissements déjà installés.

create table if not exists public.leaderboard_entries (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  mode text not null check (mode in ('solo', 'duo', 'trio', 'escouade', 'tous')),
  victories integer not null check (victories between 0 and 100000),
  eliminations integer not null check (eliminations between 0 and 1000000),
  level integer check (level is null or level between 1 and 10000),
  proof_url text check (proof_url is null or (char_length(proof_url) <= 500 and proof_url like 'https://%')),
  points integer generated always as (victories * 10 + eliminations) stored,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

alter table public.leaderboard_entries enable row level security;
revoke all on table public.leaderboard_entries from anon, authenticated;
grant select, insert on table public.leaderboard_entries to anon;
grant select, insert, update, delete on table public.leaderboard_entries to authenticated;

drop policy if exists "Public can submit pending leaderboard entries" on public.leaderboard_entries;
create policy "Public can submit pending leaderboard entries"
on public.leaderboard_entries
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, null)
);

drop policy if exists "Approved leaderboard entries are public" on public.leaderboard_entries;
create policy "Approved leaderboard entries are public"
on public.leaderboard_entries
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Team can manage leaderboard entries" on public.leaderboard_entries;
create policy "Team can manage leaderboard entries"
on public.leaderboard_entries
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop trigger if exists leaderboard_entries_set_submitter_ip on public.leaderboard_entries;
create trigger leaderboard_entries_set_submitter_ip
before insert on public.leaderboard_entries
for each row execute function public.set_submitter_ip();

select 'Classement prêt' as resultat;

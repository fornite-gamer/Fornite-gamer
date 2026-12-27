-- Fortnite Gamer : bannissement des membres indésirables
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Les adresses IP sont enregistrées seulement pour les nouveaux envois
-- et servent à la modération et à la sécurité du site.

create table if not exists public.member_bans (
  id uuid primary key default gen_random_uuid(),
  pseudo text check (pseudo is null or char_length(trim(pseudo)) between 2 and 40),
  email text check (email is null or (char_length(email) between 5 and 120 and position('@' in email) > 1)),
  ip_address inet,
  reason text not null check (char_length(trim(reason)) between 3 and 300),
  active boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  check (pseudo is not null or email is not null or ip_address is not null)
);

alter table public.member_bans enable row level security;
revoke all on table public.member_bans from anon, authenticated;
grant select, insert, update, delete on table public.member_bans to authenticated;

drop policy if exists "Team can manage member bans" on public.member_bans;
create policy "Team can manage member bans"
on public.member_bans
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

create or replace function public.current_client_ip()
returns inet
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  forwarded text;
begin
  forwarded := nullif(trim(split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1)), '');
  if forwarded is null then
    return null;
  end if;
  return forwarded::inet;
exception
  when others then
    return null;
end;
$$;

create or replace function public.is_banned(check_pseudo text default null, check_email text default null)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.member_bans b
    where b.active
      and (b.expires_at is null or b.expires_at > now())
      and (
        (b.pseudo is not null and check_pseudo is not null and lower(trim(b.pseudo)) = lower(trim(check_pseudo)))
        or (b.email is not null and check_email is not null and lower(trim(b.email)) = lower(trim(check_email)))
        or (b.ip_address is not null and public.current_client_ip() is not null and b.ip_address = public.current_client_ip())
      )
  );
$$;

revoke all on function public.current_client_ip() from public;
revoke all on function public.is_banned(text, text) from public;
grant execute on function public.current_client_ip() to anon, authenticated;
grant execute on function public.is_banned(text, text) to anon, authenticated;

alter table public.photo_submissions add column if not exists submitter_ip inet;
alter table public.community_posts add column if not exists submitter_ip inet;
alter table public.team_applications add column if not exists submitter_ip inet;

create or replace function public.set_submitter_ip()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.submitter_ip := public.current_client_ip();
  return new;
end;
$$;

drop trigger if exists set_photo_submitter_ip on public.photo_submissions;
create trigger set_photo_submitter_ip
before insert on public.photo_submissions
for each row execute function public.set_submitter_ip();

drop trigger if exists set_community_submitter_ip on public.community_posts;
create trigger set_community_submitter_ip
before insert on public.community_posts
for each row execute function public.set_submitter_ip();

drop trigger if exists set_team_submitter_ip on public.team_applications;
create trigger set_team_submitter_ip
before insert on public.team_applications
for each row execute function public.set_submitter_ip();

drop policy if exists "Tout le monde propose une photo" on public.photo_submissions;
create policy "Tout le monde propose une photo"
on public.photo_submissions
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, null)
);

drop policy if exists "Tout le monde écrit un moment" on public.community_posts;
create policy "Tout le monde écrit un moment"
on public.community_posts
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, null)
);

drop policy if exists "Public can submit pending team applications" on public.team_applications;
create policy "Public can submit pending team applications"
on public.team_applications
for insert
to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, email)
);

drop policy if exists "Tout le monde envoie une photo" on storage.objects;
create policy "Tout le monde envoie une photo"
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'game-photos'
  and name like 'pending/%'
  and not public.is_banned(null, null)
);

select 'Bannissements prêts' as resultat;

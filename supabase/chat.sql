-- Fortnite Gamer : chat de conversation entre membres
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Nécessite les scripts des rôles et des bannissements déjà installés.

create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  pseudo text not null check (char_length(trim(pseudo)) between 2 and 40),
  message text not null check (char_length(trim(message)) between 1 and 280),
  status text not null default 'approved' check (status in ('approved', 'rejected')),
  submitter_ip inet,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null
);

alter table public.chat_messages enable row level security;
revoke all on table public.chat_messages from anon, authenticated;
grant select, insert on table public.chat_messages to anon;
grant select, insert, update, delete on table public.chat_messages to authenticated;

drop policy if exists "Public can send chat messages" on public.chat_messages;
create policy "Public can send chat messages"
on public.chat_messages
for insert
to anon, authenticated
with check (
  status = 'approved'
  and reviewed_at is null
  and reviewed_by is null
  and not public.is_banned(pseudo, null)
);

drop policy if exists "Approved chat messages are public" on public.chat_messages;
create policy "Approved chat messages are public"
on public.chat_messages
for select
to anon, authenticated
using (status = 'approved');

drop policy if exists "Team can manage chat messages" on public.chat_messages;
create policy "Team can manage chat messages"
on public.chat_messages
for all
to authenticated
using (public.current_team_role() in ('admin', 'moderator'))
with check (public.current_team_role() in ('admin', 'moderator'));

drop trigger if exists chat_messages_set_submitter_ip on public.chat_messages;
create trigger chat_messages_set_submitter_ip
before insert on public.chat_messages
for each row execute function public.set_submitter_ip();

select 'Chat prêt' as resultat;

-- Fortnite Gamer : journal du serveur dans l’espace admin
-- À exécuter une fois dans Supabase > SQL Editor > New query.
-- Le journal enregistre les entrées reçues, les publications, les retraits
-- et les actions importantes de l’équipe. Il est visible seulement par l’admin.

create table if not exists public.activity_log (
  id uuid primary key default gen_random_uuid(),
  direction text not null check (direction in ('entree', 'sortie', 'action')),
  event_type text not null check (char_length(event_type) between 3 and 80),
  title text not null check (char_length(title) between 3 and 160),
  details text check (details is null or char_length(details) <= 1000),
  actor_name text check (actor_name is null or char_length(actor_name) <= 120),
  actor_role text check (actor_role is null or char_length(actor_role) <= 40),
  ip_address inet,
  source_table text check (source_table is null or char_length(source_table) <= 80),
  source_id uuid,
  dedupe_key text unique,
  created_at timestamptz not null default now()
);

create index if not exists activity_log_created_at_idx
on public.activity_log (created_at desc);

alter table public.activity_log enable row level security;
revoke all on table public.activity_log from anon, authenticated;
grant select on table public.activity_log to authenticated;

drop policy if exists "Admin can read activity log" on public.activity_log;
create policy "Admin can read activity log"
on public.activity_log
for select
to authenticated
using (public.current_team_role() = 'admin');

create or replace function public.log_site_activity()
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
  event_details text;
  member_name text;
  team_name text;
  team_role text;
  event_ip inet;
  record_id uuid;
begin
  if tg_op = 'DELETE' then
    row_data := to_jsonb(old);
  else
    row_data := to_jsonb(new);
  end if;

  if tg_op = 'UPDATE' then
    old_data := to_jsonb(old);
  end if;

  record_id := nullif(row_data ->> 'id', '')::uuid;
  member_name := coalesce(
    nullif(row_data ->> 'pseudo', ''),
    nullif(row_data ->> 'author_name', ''),
    nullif(row_data ->> 'display_name', '')
  );

  select display_name, role
  into team_name, team_role
  from public.profiles
  where id = auth.uid();

  begin
    event_ip := nullif(row_data ->> 'submitter_ip', '')::inet;
  exception
    when others then
      event_ip := null;
  end;

  if event_ip is null then
    event_ip := public.current_client_ip();
  end if;

  if tg_table_name = 'photo_submissions' then
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'photo_recue';
      event_title := '📸 Photo reçue';
      event_details := coalesce(row_data ->> 'title', 'Photo sans titre') || ' • En attente de modération';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'sortie';
      if row_data ->> 'status' = 'approved' then
        event_name := 'photo_publiee';
        event_title := '🖼️ Photo publiée dans la galerie';
      else
        event_name := 'photo_retiree';
        event_title := '🗑️ Photo refusée ou retirée';
      end if;
      event_details := coalesce(row_data ->> 'title', 'Photo sans titre');
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'photo_supprimee';
      event_title := '🗑️ Photo supprimée du serveur';
      event_details := coalesce(row_data ->> 'title', 'Photo sans titre');
    else
      return new;
    end if;

  elsif tg_table_name = 'community_posts' then
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'message_communaute_recu';
      event_title := '💬 Moment de jeu reçu';
      event_details := coalesce(row_data ->> 'title', 'Message sans titre') || ' • En attente de modération';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'sortie';
      if row_data ->> 'status' = 'approved' then
        event_name := 'message_communaute_publie';
        event_title := '💬 Moment de jeu publié';
      else
        event_name := 'message_communaute_retire';
        event_title := '🗑️ Moment de jeu refusé ou retiré';
      end if;
      event_details := coalesce(row_data ->> 'title', 'Message sans titre');
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'message_communaute_supprime';
      event_title := '🗑️ Moment de jeu supprimé du serveur';
      event_details := coalesce(row_data ->> 'title', 'Message sans titre');
    else
      return new;
    end if;

  elsif tg_table_name = 'team_applications' then
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'candidature_recue';
      event_title := '🤝 Candidature reçue';
      event_details := 'Rôle souhaité : ' || coalesce(row_data ->> 'desired_role', 'non précisé') || ' • En attente';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'action';
      if row_data ->> 'status' = 'approved' then
        event_name := 'candidature_approuvee';
        event_title := '✅ Candidature approuvée';
      else
        event_name := 'candidature_refusee';
        event_title := '❌ Candidature refusée';
      end if;
      event_details := 'Rôle souhaité : ' || coalesce(row_data ->> 'desired_role', 'non précisé');
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'candidature_supprimee';
      event_title := '🗑️ Candidature supprimée du serveur';
      event_details := 'Rôle souhaité : ' || coalesce(row_data ->> 'desired_role', 'non précisé');
    else
      return new;
    end if;

  elsif tg_table_name = 'leaderboard_entries' then
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'resultat_classement_recu';
      event_title := '👑 Résultat de classement reçu';
      event_details := coalesce(row_data ->> 'victories', '0') || ' victoires • '
        || coalesce(row_data ->> 'eliminations', '0') || ' éliminations • '
        || coalesce(row_data ->> 'points', '0') || ' points • En attente';
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'sortie';
      if row_data ->> 'status' = 'approved' then
        event_name := 'resultat_classement_publie';
        event_title := '👑 Joueur publié dans le classement';
      else
        event_name := 'resultat_classement_retire';
        event_title := '🗑️ Résultat refusé ou retiré du classement';
      end if;
      event_details := coalesce(row_data ->> 'points', '0') || ' points';
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'resultat_classement_supprime';
      event_title := '🗑️ Résultat supprimé du serveur';
      event_details := coalesce(row_data ->> 'points', '0') || ' points';
    else
      return new;
    end if;

  elsif tg_table_name = 'chat_messages' then
    if tg_op = 'INSERT' then
      event_direction := 'entree';
      event_name := 'message_chat_recu';
      event_title := '💬 Message reçu dans le chat';
      event_details := left(coalesce(row_data ->> 'message', ''), 280);
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'status', '') <> coalesce(row_data ->> 'status', '') then
      event_direction := 'sortie';
      event_name := 'message_chat_retire';
      event_title := '🗑️ Message retiré du chat';
      event_details := left(coalesce(row_data ->> 'message', ''), 280);
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'message_chat_supprime';
      event_title := '🗑️ Message du chat supprimé du serveur';
      event_details := left(coalesce(row_data ->> 'message', ''), 280);
    else
      return new;
    end if;

  elsif tg_table_name = 'news_posts' then
    if tg_op = 'INSERT' then
      event_direction := 'sortie';
      event_name := 'actualite_creee';
      if coalesce((row_data ->> 'published')::boolean, false) then
        event_title := '📰 Actualité publiée';
      else
        event_title := '📝 Actualité enregistrée en brouillon';
      end if;
      event_details := coalesce(row_data ->> 'title', 'Actualité sans titre');
    elsif tg_op = 'UPDATE' then
      event_direction := 'sortie';
      event_name := 'actualite_modifiee';
      if coalesce(old_data ->> 'published', '') <> coalesce(row_data ->> 'published', '') then
        if coalesce((row_data ->> 'published')::boolean, false) then
          event_title := '📰 Actualité publiée';
        else
          event_title := '🙈 Actualité masquée';
        end if;
      elsif coalesce(old_data ->> 'pinned', '') <> coalesce(row_data ->> 'pinned', '') then
        if coalesce((row_data ->> 'pinned')::boolean, false) then
          event_title := '📌 Actualité épinglée';
        else
          event_title := '📌 Actualité désépinglée';
        end if;
      else
        event_title := '📰 Actualité modifiée';
      end if;
      event_details := coalesce(row_data ->> 'title', 'Actualité sans titre');
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'actualite_supprimee';
      event_title := '🗑️ Actualité supprimée du serveur';
      event_details := coalesce(row_data ->> 'title', 'Actualité sans titre');
    end if;

  elsif tg_table_name = 'member_bans' then
    member_name := coalesce(member_name, nullif(row_data ->> 'pseudo', ''), nullif(row_data ->> 'email', ''), nullif(row_data ->> 'ip_address', ''));
    if tg_op = 'INSERT' then
      event_direction := 'action';
      event_name := 'membre_banni';
      event_title := '🚫 Membre banni';
      event_details := 'Raison : ' || coalesce(row_data ->> 'reason', 'non précisée');
    elsif tg_op = 'UPDATE' and coalesce(old_data ->> 'active', '') <> coalesce(row_data ->> 'active', '') then
      event_direction := 'action';
      if coalesce((row_data ->> 'active')::boolean, false) then
        event_name := 'membre_rebanni';
        event_title := '🚫 Bannissement réactivé';
      else
        event_name := 'membre_debanni';
        event_title := '✅ Membre débanni';
      end if;
      event_details := 'Raison : ' || coalesce(row_data ->> 'reason', 'non précisée');
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'bannissement_supprime';
      event_title := '🗑️ Bannissement supprimé du serveur';
      event_details := 'Raison : ' || coalesce(row_data ->> 'reason', 'non précisée');
    else
      return new;
    end if;

  elsif tg_table_name = 'profiles' then
    if tg_op = 'INSERT' then
      event_direction := 'action';
      event_name := 'role_equipe_ajoute';
      event_title := '🛡️ Rôle d’équipe ajouté';
    elsif tg_op = 'UPDATE' then
      event_direction := 'action';
      event_name := 'role_equipe_modifie';
      event_title := '🛡️ Rôle d’équipe modifié';
    elsif tg_op = 'DELETE' then
      event_direction := 'sortie';
      event_name := 'role_equipe_retire';
      event_title := '🗑️ Rôle d’équipe retiré';
    end if;
    event_details := 'Rôle : ' || coalesce(row_data ->> 'role', 'non précisé');

  else
    return coalesce(new, old);
  end if;

  insert into public.activity_log (
    direction,
    event_type,
    title,
    details,
    actor_name,
    actor_role,
    ip_address,
    source_table,
    source_id
  ) values (
    event_direction,
    event_name,
    event_title,
    nullif(left(coalesce(event_details, ''), 1000), ''),
    coalesce(team_name, member_name),
    coalesce(team_role, case when tg_op = 'INSERT' and tg_table_name <> 'news_posts' then 'membre' else null end),
    event_ip,
    tg_table_name,
    record_id
  );

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

revoke all on function public.log_site_activity() from public;

drop trigger if exists activity_log_photo_submissions on public.photo_submissions;
create trigger activity_log_photo_submissions
after insert or update or delete on public.photo_submissions
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_community_posts on public.community_posts;
create trigger activity_log_community_posts
after insert or update or delete on public.community_posts
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_team_applications on public.team_applications;
create trigger activity_log_team_applications
after insert or update or delete on public.team_applications
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_leaderboard_entries on public.leaderboard_entries;
create trigger activity_log_leaderboard_entries
after insert or update or delete on public.leaderboard_entries
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_chat_messages on public.chat_messages;
create trigger activity_log_chat_messages
after insert or update or delete on public.chat_messages
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_news_posts on public.news_posts;
create trigger activity_log_news_posts
after insert or update or delete on public.news_posts
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_member_bans on public.member_bans;
create trigger activity_log_member_bans
after insert or update or delete on public.member_bans
for each row execute function public.log_site_activity();

drop trigger if exists activity_log_profiles on public.profiles;
create trigger activity_log_profiles
after insert or update or delete on public.profiles
for each row execute function public.log_site_activity();

-- Ajoute aussi l’activité déjà présente sur le serveur, sans doublon si le
-- script est exécuté une deuxième fois.
insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'entree', 'photo_recue', '📸 Photo reçue', title || ' • Statut actuel : ' || status,
       pseudo, 'membre', submitter_ip, 'photo_submissions', id,
       'backfill:photo_submissions:' || id::text, created_at
from public.photo_submissions
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'entree', 'message_communaute_recu', '💬 Moment de jeu reçu', title || ' • Statut actuel : ' || status,
       pseudo, 'membre', submitter_ip, 'community_posts', id,
       'backfill:community_posts:' || id::text, created_at
from public.community_posts
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'entree', 'candidature_recue', '🤝 Candidature reçue',
       'Rôle souhaité : ' || desired_role || ' • Statut actuel : ' || status,
       pseudo, 'membre', submitter_ip, 'team_applications', id,
       'backfill:team_applications:' || id::text, created_at
from public.team_applications
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'entree', 'resultat_classement_recu', '👑 Résultat de classement reçu',
       victories::text || ' victoires • ' || eliminations::text || ' éliminations • ' || points::text || ' points • Statut actuel : ' || status,
       pseudo, 'membre', submitter_ip, 'leaderboard_entries', id,
       'backfill:leaderboard_entries:' || id::text, created_at
from public.leaderboard_entries
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'entree', 'message_chat_recu', '💬 Message reçu dans le chat', left(message, 280),
       pseudo, 'membre', submitter_ip, 'chat_messages', id,
       'backfill:chat_messages:' || id::text, created_at
from public.chat_messages
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, source_table, source_id, dedupe_key, created_at)
select 'sortie', 'actualite_creee',
       case when published then '📰 Actualité publiée' else '📝 Actualité enregistrée en brouillon' end,
       title, author_name, 'équipe', 'news_posts', id,
       'backfill:news_posts:' || id::text, created_at
from public.news_posts
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, ip_address, source_table, source_id, dedupe_key, created_at)
select 'action', 'membre_banni', '🚫 Membre banni', 'Raison : ' || reason,
       coalesce(pseudo, email, ip_address::text), 'équipe', ip_address, 'member_bans', id,
       'backfill:member_bans:' || id::text, created_at
from public.member_bans
on conflict (dedupe_key) do nothing;

insert into public.activity_log (direction, event_type, title, details, actor_name, actor_role, source_table, source_id, dedupe_key, created_at)
select 'action', 'role_equipe_ajoute', '🛡️ Rôle d’équipe ajouté', 'Rôle : ' || role,
       coalesce(display_name, email), role, 'profiles', id,
       'backfill:profiles:' || id::text, created_at
from public.profiles
on conflict (dedupe_key) do nothing;

select 'Journal du serveur prêt' as resultat;

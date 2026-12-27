# Fortnite Gamer

Site communautaire indépendant de fans, publié avec GitHub Pages :
https://fornite-gamer.github.io/Fornite-gamer/

Le fondateur est présenté seulement sous le pseudo **Sylverstart** ou le nom **Admin**. Son prénom réel ne doit pas apparaître sur Fortnite Gamer ni sur GTA 6 Gamer.

## Galerie et formulaires

- La page d’accueil est `index.html`.
- La galerie charge les médias approuvés depuis `gallery.json`.
- Les visiteurs proposent une photo ou une vidéo depuis le formulaire du site. Le formulaire prépare une demande publique dans les **Issues** GitHub; le visiteur doit y glisser son fichier avant de publier la demande.
- Les signalements sont préparés dans l’application de courriel du visiteur afin de ne pas publier les détails dans une Issue publique.

## Modérer un envoi

1. Ouvre l’onglet **Issues** du dépôt.
2. Vérifie le média, son auteur, sa description et l’absence d’information personnelle sensible.
3. Si le média est approuvé, télécharge le fichier joint et ajoute-le dans le dossier `gallery/` avec un nom simple, sans espaces.
4. Ajoute une entrée correspondante dans `gallery.json` (voir l’exemple dans `gallery/README.md`).
5. Ferme l’Issue après publication, ou explique poliment le refus avant de la fermer.

## Identification admin / modérateur

- La page de connexion de l’équipe est `admin.html`.
- Les comptes sont gérés par Supabase Auth; aucun mot de passe n’est stocké dans ce dépôt.
- La table PostgreSQL `profiles` assigne le rôle `admin` ou `moderator`. Son schéma et ses règles RLS sont dans `supabase/schema.sql`.
- Les inscriptions publiques doivent rester désactivées dans Supabase. L’administrateur crée les comptes de l’équipe manuellement, puis leur assigne un rôle dans `profiles`.
- La clé Supabase présente dans `admin.html` est la clé publique publishable. Ne jamais ajouter de clé secrète ou `service_role` au dépôt.

## Photos de game de la communauté

- Tout le monde peut proposer une photo depuis la section « Ajoute ta photo de game » du site, sans compte GitHub.
- Les photos sont optimisées dans le navigateur, envoyées dans le bucket Supabase Storage `game-photos`, puis inscrites dans `photo_submissions` avec le statut `pending`.
- Un admin ou un modérateur approuve ou refuse chaque photo dans `admin.html`. Seules les photos `approved` sont chargées dans la galerie publique; une photo refusée est supprimée du stockage. Dans `admin.html`, la section « Photos publiées » permet aussi de supprimer définitivement une photo déjà approuvée.
- Le schéma, le bucket et les règles RLS sont dans `supabase/photos.sql`, à exécuter après `supabase/schema.sql`.

## Page communauté

- `communaute.html` permet à tout le monde d’écrire un moment de jeu (pseudo, type, titre et message), sans compte.
- Les messages sont inscrits dans `community_posts` avec le statut `pending`, puis approuvés ou refusés par l’équipe dans `admin.html`.
- Seuls les messages `approved` apparaissent publiquement sur la page communauté. Dans `admin.html`, la section « Messages publiés » permet de supprimer un commentaire déjà approuvé.
- Le schéma et les règles RLS sont dans `supabase/community.sql`, à exécuter après `supabase/schema.sql`.

## Sécurité

Ne publie jamais de mot de passe, de clé privée ou d’information personnelle dans ce dépôt. L’accès d’administration et de modération dépend des permissions GitHub.

Communauté indépendante de fans — non affiliée à Epic Games.


## Section Équipe et candidatures

La section « Notre équipe » présente l’administrateur et les rôles recherchés. Le formulaire « Rejoindre l’équipe » envoie des candidatures privées dans `public.team_applications`; seuls les comptes admin et modérateur peuvent les lire dans `admin.html`, sous « Candidatures pour l’équipe ». Approuver une candidature ne crée pas automatiquement un compte : l’administrateur doit ensuite contacter la personne et créer son accès dans Supabase si elle est retenue. Le schéma à installer une fois se trouve dans `supabase/team.sql`.


## Bannissement de membres

Dans `admin.html`, la section « Membres bannis » permet de bloquer un pseudo, un courriel ou une adresse IP, temporairement ou de façon permanente, puis de débannir. Les nouveaux envois de photos, messages communautaires et candidatures enregistrent l’adresse IP de connexion dans `submitter_ip`, visible seulement par l’équipe; les boutons « Bannir » des files de modération utilisent le pseudo et l’IP de l’envoi. Le schéma à installer une fois se trouve dans `supabase/bans.sql`. Une IP peut être partagée ou changer, et un VPN peut la masquer : le bannissement par IP complète donc la modération, sans la remplacer.


## Actualités Fortnite

La page d’accueil affiche les six dernières actualités publiées dans `public.news_posts`, les épinglées d’abord. Dans `admin.html`, la section « Actualités Fortnite » permet à l’équipe de publier une annonce, une mise à jour, un événement ou une astuce, avec résumé, texte complet, image et lien source optionnels, modification, épinglage, brouillon, masquage et suppression. Le schéma à installer une fois se trouve dans `supabase/news.sql`.


## Classement des joueurs

La page d’accueil affiche les dix meilleurs joueurs approuvés de `public.leaderboard_entries`. Les points sont calculés ainsi : victoires × 10 + éliminations. Tout le monde peut proposer ses statistiques (pseudo, mode, victoires, éliminations, niveau et preuve optionnels), mais le résultat reste en attente jusqu’à l’approbation de l’équipe dans `admin.html`. Les membres bannis sont bloqués et l’IP des nouveaux envois est visible seulement par l’équipe. Le schéma à installer une fois se trouve dans `supabase/leaderboard.sql`.


## Chat des membres

La page `chat.html` permet aux membres de discuter en direct avec leur pseudo Fortnite. Les 50 derniers messages approuvés de `public.chat_messages` s’affichent et la conversation se rafraîchit toutes les cinq secondes. Les messages apparaissent immédiatement, mais l’équipe peut les supprimer et bannir un membre depuis la section « Chat des membres » de `admin.html`. Les membres bannis sont bloqués et l’IP des messages est visible seulement par l’équipe. Le schéma à installer une fois se trouve dans `supabase/chat.sql`.


## Journal du serveur

Dans `admin.html`, la section « Journal du serveur » est réservée à l’administrateur. Elle affiche les 200 activités les plus récentes du serveur Supabase : entrées reçues (photos, moments de jeu, candidatures, résultats de classement et messages du chat), sorties (publications, refus, retraits et suppressions) et actions de l’équipe (actualités, bannissements, débannissements et rôles). Des filtres Entrées / Sorties / Actions et une recherche par pseudo, titre ou IP sont offerts, avec rafraîchissement automatique toutes les 15 secondes. Le schéma à installer une fois se trouve dans `supabase/activity.sql`; il ajoute aussi l’activité déjà présente, sans doublon. Le journal ne montre pas les simples visites de pages sur GitHub Pages.


## Événements et tournois

La page d’accueil affiche les événements publiés dans `public.events` : tournois, parties communautaires et concours, avec date, mode, places, prix et règles. Tout le monde peut s’inscrire à un événement ouvert depuis le formulaire public; l’inscription est enregistrée dans `public.event_registrations` avec le statut `pending`, puis approuvée ou refusée par l’équipe dans `admin.html`, sous « Événements et tournois ». Les membres bannis sont bloqués, l’IP des inscriptions est visible seulement par l’équipe, et l’activité des événements et des inscriptions apparaît dans le Journal du serveur. Le schéma à installer une fois, après le journal, se trouve dans `supabase/events.sql`.


## Teams de joueurs

La page d’accueil affiche les teams de joueurs approuvées dans `public.player_teams`. Tout le monde peut proposer une team (nom, capitaine, mode, plateforme, nombre de joueurs, disponibilités et description) ou demander à rejoindre une team qui recrute; les teams et les demandes restent en attente jusqu’à l’approbation de l’équipe dans `admin.html`, sous « Teams de joueurs ». Le capitaine compte comme premier joueur, la capacité maximale est vérifiée avant l’ajout d’un membre, les membres bannis sont bloqués, les courriels et IP restent visibles seulement par l’équipe, et l’activité apparaît dans le Journal du serveur. Le schéma à installer une fois, après le journal, se trouve dans `supabase/player-teams.sql`.

## Membres gratuits

La section « Abonnement gratuit » présente les avantages du membre gratuit, sans membre payant pour le moment : chat, photos de game, moments de jeu, classement, événements, teams de joueurs et actualités. Tout le monde peut envoyer une inscription gratuite avec son pseudo Fortnite, son courriel et sa plateforme; elle est enregistrée dans `public.free_members` avec le statut `pending`, puis approuvée ou refusée par l’équipe dans `admin.html`, sous « Membres gratuits ». Après approbation, seuls le pseudo, la plateforme et la date d’inscription apparaissent publiquement; le courriel et l’IP restent visibles seulement par l’équipe. Les membres bannis sont bloqués et l’activité apparaît dans le Journal du serveur. Le schéma à installer une fois, après le journal, se trouve dans `supabase/free-members.sql`.


## GTA 6 Gamer

La page d’accueil relie le nouveau site « GTA 6 Gamer » avec un bouton dans la section principale, un lien dans la navigation et une carte rouge, jaune et bleu à `#gta6-gamer`. Sa première page communautaire et actualités est publiée dans `gta-6-gamer/index.html`. Les actualités GTA 6 publiées par l’équipe sont chargées depuis Supabase (`supabase/gta-news.sql`) et gérées dans la section « 🌴 Actualités GTA 6 Gamer » de l’admin. Toutes les pages publiques GTA 6 Gamer et l’espace admin commun utilisent les mêmes couleurs que la première page : rouge, jaune, bleu et fond de nuit.

## Modérateurs

Dans `admin.html`, la section « Modérateurs » est réservée à l’administrateur. Elle permet d’ajouter un modérateur directement depuis l’espace admin avec son nom ou pseudo, son courriel et un mot de passe temporaire, de voir l’équipe du site et de retirer l’accès d’un modérateur. La création du compte passe par la fonction Supabase Edge Function `manage-moderators`, dont le code se trouve dans `supabase/functions/manage-moderators/index.ts`; elle doit être déployée une fois dans Supabase avec ce nom exact. La fonction vérifie que la personne connectée est administratrice avant de créer ou réactiver le compte et d’assigner le rôle `moderator` dans `public.profiles`. La clé secrète Supabase reste dans la fonction et n’est jamais envoyée au navigateur. Chaque membre de l’équipe peut ensuite changer son propre mot de passe dans la section « Mon mot de passe » de `admin.html`.

GTA 6 Gamer reprend aussi les boutons et fonctions de Fortnite Gamer, adaptés à GTA 6 : classement, événements, teams, galerie, abonnement gratuit, ajout de photo, chat, communauté, équipe, signalement, admin et modérateur. Les données Fortnite et GTA 6 sont séparées par la colonne `site` (`supabase/gta-functions.sql`); l’admin, les modérateurs, les bannissements et le journal restent communs.

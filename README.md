# Fortnite Gamer

Site communautaire indépendant de fans, publié avec GitHub Pages :
https://fornite-gamer.github.io/Fornite-gamer/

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

## Sécurité

Ne publie jamais de mot de passe, de clé privée ou d’information personnelle dans ce dépôt. L’accès d’administration et de modération dépend des permissions GitHub.

Communauté indépendante de fans — non affiliée à Epic Games.

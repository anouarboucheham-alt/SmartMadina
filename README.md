# Madina

Plateforme web reliant trois acteurs du recyclage :

- **Fournisseur** : publie ses déchets et répond aux offres.
- **Collecteur** : achète, enlève, trie et revend en lots.
- **Recycleur** : achète les lots triés.

Paiement à la livraison. Le paiement par carte est proposé, mais l'encaissement n'est pas encore activé.

## Technologies
HTML, CSS, JavaScript et Supabase (authentification et base PostgreSQL avec règles d'accès).

## Installation
1. Créer un projet Supabase et exécuter `schema.sql` dans le SQL Editor.
2. Dans `index.html`, remplacer l'adresse du projet et la clé publiable (`sb_publishable_…`).
3. Ne jamais publier de clé secrète.
4. Héberger `index.html` et `confidentialite.html` (GitHub Pages, Netlify…).

## Statut
Prototype en cours de test. La politique de confidentialité est un brouillon à compléter.

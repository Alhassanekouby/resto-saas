# resto-saas — Plateforme SaaS de gestion des restaurants

Projet dirigé par Alhassane DIALLO. Pays pilote : Guinée (franc guinéen, GNF), puis Sénégal (franc CFA, XOF).

## Contenu du Sprint 1 (fondations SaaS)

| Élément | Fichier | User story |
| --- | --- | --- |
| Règles de sécurité multi-tenant | `firestore.rules`, `storage.rules` | F4 |
| Tests d'isolation entre entreprises | `tests/rules/firestore.rules.test.ts` | F4, scénarios 1, 2 et 23 |
| Création d'une entreprise | `functions/src/handlers/createCompany.ts` | F1 |
| Création d'un établissement | `functions/src/handlers/createRestaurant.ts` | F2 |
| Invitation d'un employé avec un rôle | `functions/src/handlers/inviteEmployee.ts` | F3 |
| Règles métier (qui peut faire quoi) | `functions/src/domain/` | F1 à F3 |
| Paramètres par pays (Guinée, Sénégal) | `functions/src/domain/countries.ts` | Note de conformité |
| Premier super administrateur | `functions/scripts/set-super-admin.ts` | F1 |
| **Sprint 2** — Règles et tests du catalogue | `firestore.rules`, `tests/rules/catalog.rules.test.ts` | M1, M2, scénario 4 |
| **Sprint 2** — Onglet Menu (catégories, produits, options, disponibilité) | `apps/staff/lib/pages/menu_page.dart`, `apps/staff/lib/widgets/product_dialog.dart` | M1, M2 |

Back-office Flutter Web : `apps/staff` (connexion, entreprises, établissements, employés).

## Prérequis (Mac Intel ou Apple)

- Node.js 22 ou plus
- Java JDK 25 ou plus (exigé par les émulateurs Firebase)
- Firebase CLI 16
- Flutter (canal stable) avec Chrome

## Tests

Toutes les commandes se lancent depuis le dossier `resto-saas`.

```bash
# Dépendances (une seule fois)
npm --prefix functions install
npm --prefix tests/rules install

# Règles métier (sans émulateur)
npm --prefix functions test
```

Tests de sécurité Firestore, en **deux onglets** du Terminal :

```bash
# Onglet 1 : laisser tourner
firebase emulators:start --only firestore

# Onglet 2 (Cmd + T)
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm --prefix tests/rules test
```

## Lancer le back-office en local

```bash
# Onglet 1 : compiler les fonctions puis démarrer tous les émulateurs
npm --prefix functions run build
firebase emulators:start

# Onglet 2 : créer le super administrateur de test (une fois par session d'émulateurs)
npm --prefix functions run set-super-admin -- admin@test.sn MotDePasse123

# Onglet 2 : lancer l'application dans Chrome
cd apps/staff
flutter run -d chrome
```

Interface des émulateurs : http://127.0.0.1:4000 (utilisateurs, données, journaux).

Le projet `demo-resto-saas` est un projet local : rien n'est envoyé sur Internet.

## Règles d'or

1. Aucune clé, aucun mot de passe, aucun fichier de compte de service dans Git (voir `.gitignore`).
2. Une modification de `firestore.rules` doit garder tous les tests au vert.
3. Les montants sont des entiers en francs CFA ; les taux de TVA sont en points de base (1800 = 18 %).
4. Toute écriture sensible (commande, paiement, rôle, caisse) passe par une Cloud Function.

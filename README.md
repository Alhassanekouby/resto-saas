# resto-saas — Plateforme SaaS de gestion des restaurants

Projet dirigé par Alhassane DIALLO. Pays pilote : Sénégal (franc CFA, XOF).

## Contenu du Sprint 1 (fondations SaaS)

| Élément | Fichier | User story |
| --- | --- | --- |
| Règles de sécurité multi-tenant | `firestore.rules`, `storage.rules` | F4 |
| Tests d'isolation entre entreprises | `tests/rules/firestore.rules.test.ts` | F4, scénarios 1, 2 et 23 |
| Création d'une entreprise | `functions/src/handlers/createCompany.ts` | F1 |
| Création d'un établissement | `functions/src/handlers/createRestaurant.ts` | F2 |
| Invitation d'un employé avec un rôle | `functions/src/handlers/inviteEmployee.ts` | F3 |
| Règles métier (qui peut faire quoi) | `functions/src/domain/` | F1 à F3 |
| Paramètres fiscaux du Sénégal | `functions/src/domain/countries.ts` | Note de conformité |
| Premier super administrateur | `functions/scripts/set-super-admin.ts` | F1 |

Les applications Flutter arrivent dans la suite du Sprint 1 (`apps/` et `packages/`).

## Prérequis (Mac)

- Node.js 22
- **Java JDK 25 ou plus** (exigé par les émulateurs Firebase récents)
- Firebase CLI (`firebase --version`)

## Commandes

Toutes les commandes se lancent depuis le dossier `resto-saas`.

```bash
# 1. Installer les dépendances (une seule fois)
npm --prefix functions install
npm --prefix tests/rules install

# 2. Tests des règles métier (rapides, sans émulateur)
npm --prefix functions test

# 3. Tests des règles de sécurité Firestore (avec l'émulateur)
firebase emulators:exec --only firestore "npm --prefix tests/rules test"

# 4. Lancer tous les émulateurs (interface sur http://localhost:4000)
npm --prefix functions run build
firebase emulators:start

# 5. Dans un second terminal, pendant que les émulateurs tournent :
#    créer le premier super administrateur
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
GCLOUD_PROJECT=resto-saas-dev npm --prefix functions run set-super-admin -- ton.email@exemple.com
```

## Règles d'or

1. Aucune clé, aucun mot de passe, aucun fichier de compte de service dans Git (voir `.gitignore`).
2. Une modification de `firestore.rules` doit garder tous les tests au vert.
3. Les montants sont des entiers en francs CFA ; les taux de TVA sont en points de base (1800 = 18 %).
4. Toute écriture sensible (commande, paiement, rôle, caisse) passe par une Cloud Function.

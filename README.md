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
| **Sprint 3** — Création de commande (recalcul serveur, numéro, anti-doublon) | `functions/src/handlers/createOrder.ts`, `functions/src/domain/orders.ts` | C1 à C4 |
| **Sprint 3** — Menu public et suivi de commande (règles + tests) | `firestore.rules`, `tests/rules/ordering.rules.test.ts` | Scénarios 6 et 7 |
| **Sprint 3** — Paquet partagé (panier, écran de commande, suivi) | `packages/core` | C1 à C4 |
| **Sprint 3** — Application client (QR code) | `apps/client_web` | C1 à C3 |
| **Sprint 3** — Prise de commande serveur | `apps/staff/lib/pages/waiter_page.dart` | C4 |
| **Sprint 4** — Tickets cuisine par poste, statut de commande | `functions/src/domain/kitchen.ts`, `functions/src/handlers/updateKitchenTask.ts` | K1, K2, scénarios 8 à 10 |
| **Sprint 4** — Écran cuisine (KDS) | `apps/staff/lib/pages/kitchen_page.dart` | K1, K2 |
| **Sprint 4** — Borne de commande (`?mode=kiosk`) | `apps/client_web/lib/kiosk_page.dart` | C5, scénario 5 |
| **Sprint 5** — Écran public, table occupée à la commande, remise au client | `functions/src/domain/board.ts`, `functions/src/handlers/markOrderServed.ts` | P1, T1, scénario 11 |
| **Sprint 5** — Règles et tests (écran public, plan de salle) | `firestore.rules`, `tests/rules/floor.rules.test.ts` | P1, T1 |
| **Sprint 5** — Écran public (`?mode=display`) | `apps/client_web/lib/display_page.dart` | P1 |
| **Sprint 5** — Plan de salle, commandes prêtes, QR codes imprimables | `apps/staff/lib/pages/floor_page.dart`, `apps/staff/lib/pages/qr_sheet_page.dart` | T1 |
| **Sprint 6** — Paiements, caisse, ticket, annulation, remboursement | `functions/src/domain/payments.ts`, `receipt.ts`, `cancellation.ts`, `functions/src/handlers/payments.ts`, `cashSession.ts`, `cancelOrder.ts`, `refundPayment.ts` | $1 à $4, scénarios 12, 13, 19, 20, 21, 23 |
| **Sprint 6** — Prestataire mobile money simulé (webhook signé HMAC) | `functions/src/payments/provider.ts` | $1 |
| **Sprint 6** — Règles et tests (paiements, caisse, tickets) | `firestore.rules`, `tests/rules/payments.rules.test.ts` | $1 à $4 |
| **Sprint 6** — Écran caisse et ticket imprimable | `apps/staff/lib/pages/cashier_page.dart`, `apps/staff/lib/pages/receipt_page.dart` | $2, $3 |
| **Sprint 7** — Statistiques du jour tenues par le serveur | `functions/src/domain/stats.ts`, `functions/src/lib/stats.ts` | R1 |
| **Sprint 7** — Tableau de bord (CA, panier moyen, TVA, moyens de paiement, produits, caisses) | `apps/staff/lib/pages/dashboard_page.dart`, `tests/rules/dashboard.rules.test.ts` | R1 |
| **Sprint 7** — Mode hors ligne : cache local et commandes mises en attente | `packages/core/lib/src/offline.dart`, `apps/staff/lib/services/offline_queue.dart`, `apps/staff/lib/widgets/offline_banner.dart` | O1 |
| **Sprint 7** — Annulation par le serveur (onglet Commandes) | `apps/staff/lib/pages/orders_page.dart` | $4, scénario 19 |
| **Langues** — Écrans en français, anglais, espagnol et portugais (sélecteur 🌐, langue du navigateur par défaut) | `packages/core/lib/src/i18n.dart`, `packages/core/lib/src/translations.dart` | — |
| **Langues** — Messages du serveur traduits | `functions/src/i18n/` | — |
| **Langues** — Menu multilingue (traductions saisies par le restaurant) | `apps/staff/lib/widgets/translation_fields.dart`, `firestore.rules` | — |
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

Application client (menu QR code), dans un troisième onglet :

```bash
cd apps/client_web
flutter run -d chrome --web-port 5050
```

Ouvrez ensuite le lien affiché par le bouton QR d'un établissement
(onglet Établissements du back-office), par exemple
`http://localhost:5050/?c=<entreprise>&r=<établissement>&t=1`.

Interface des émulateurs : http://127.0.0.1:4000 (utilisateurs, données, journaux).

Le projet `demo-resto-saas` est un projet local : rien n'est envoyé sur Internet.

## Règles d'or

1. Aucune clé, aucun mot de passe, aucun fichier de compte de service dans Git (voir `.gitignore`).
2. Une modification de `firestore.rules` doit garder tous les tests au vert.
3. Les montants sont des entiers en francs CFA ; les taux de TVA sont en points de base (1800 = 18 %).
4. Toute écriture sensible (commande, paiement, rôle, caisse) passe par une Cloud Function.


## Paiements mobile money (Sprint 6)

Aucun opérateur n'est encore branché : avec les émulateurs, un **prestataire simulé**
joue le rôle d'Orange Money / MTN MoMo. Les boutons « Simuler : validé / refusé » de
l'écran caisse fabriquent une notification **signée** qui passe par le même traitement
que le vrai webhook `paymentWebhook`. Un paiement n'est jamais validé sans signature.
Pour brancher un vrai opérateur : implémenter `MobileMoneyProvider` dans
`functions/src/payments/provider.ts` et stocker `PAYMENT_WEBHOOK_SECRET` dans Secret Manager.
Aucune donnée de carte n'est stockée ; seuls les 4 derniers chiffres du téléphone sont conservés.

## Langues et pays

- **Au premier lancement**, un écran demande la langue (🇫🇷 Français, 🇬🇧 English,
  🇪🇸 Español, 🇵🇹 Português). « Passer » garde la **langue officielle du pays** :
  pays de l'entreprise (back-office, après connexion), pays de l'établissement
  (menu client, borne, écran public), ou à défaut pays réglé dans le navigateur.
- Le bouton à drapeau dans la barre du haut permet de changer ; le choix est mémorisé.
  Sur la borne, le choix d'un client n'est pas gardé pour le suivant.
- Un lien client peut imposer la langue : `?c=…&r=…&lang=en` (écran public).
- **16 pays d'Afrique de l'Ouest** : Bénin, Burkina Faso, Cap-Vert, Côte d'Ivoire, Gambie,
  Ghana, Guinée, Guinée-Bissau, Libéria, Mali, Mauritanie, Niger, Nigeria, Sénégal,
  Sierra Leone, Togo — devise, fuseau, TVA, identifiant fiscal, registre et langue officielle
  dans `functions/src/domain/countries.ts` (serveur) et `packages/core/lib/src/countries.dart` (écrans).
  Mauritanie : langue officielle arabe, non proposée ; le français est utilisé.
  Montants en unités entières de la devise (pas de centimes, y compris GHS, NGN, CVE…).
- Le code est écrit en français : chaque texte affiché passe par `tr('texte français')`,
  traduit dans `packages/core/lib/src/translations.dart`. Messages du serveur :
  `functions/src/i18n/messages.ts`. Menu : traductions saisies dans le back-office.

## Application Android (back-office : serveurs, cuisine, caisse)

Le back-office `apps/staff` fonctionne aussi sur Android (téléphone ou tablette).

1. Installer Android Studio (version « Mac with Intel chip » sur Mac Intel), puis le SDK.
2. Dans `apps/staff` : `flutter create --platforms=android --org com.restosaas .`
3. Autoriser la connexion aux émulateurs en développement (HTTP) dans
   `android/app/src/debug/AndroidManifest.xml` : `<application android:usesCleartextTraffic="true" />`
4. Lancer un émulateur Android, puis `flutter run` (l'appli joint les émulateurs Firebase via 10.0.2.2).
   Sur un vrai téléphone : `flutter run --dart-define=EMULATOR_HOST=<IP du Mac>` et émulateurs
   Firebase démarrés avec `host: 0.0.0.0`.

Sur Android, l'impression (tickets, QR codes) se fait pour l'instant depuis la version web ;
une imprimante de tickets Bluetooth est prévue ensuite.

## Mise en ligne sur votre projet Firebase

- Développement : `flutter run` utilise les émulateurs (projet `demo-resto-saas`), comme avant.
- Production : `flutter build web` utilise votre projet, configuré par `flutterfire configure`
  (fichiers `lib/firebase_options.dart`, à ne pas modifier à la main).
- Deux sites d'hébergement : back-office (cible `staff`) et menu client (cible `client`).
- Les Cloud Functions demandent le forfait Blaze. Compiler les fonctions (`npm --prefix functions run build`) avant chaque `firebase deploy` : la compilation automatique (predeploy) ne fonctionne pas avec le Firebase CLI autonome. Créer une alerte de budget dans Google Cloud.
- Le paiement mobile money reste désactivé en production tant qu'aucun opérateur n'est branché.
- Super administrateur en production : `set-super-admin:prod` avec une clé de compte de service
  rangée HORS du dépôt (jamais commitée), puis « Mot de passe oublié ? » pour choisir le mot de passe.

## Deux environnements en ligne

| | Projet Firebase | Back-office | Menu client | Construction |
|---|---|---|---|---|
| Tests | `saas-resto-dev` | saas-resto-dev-admin.web.app | saas-resto-dev-menu.web.app | `flutter build web` (ENV=dev par défaut) |
| Restaurants réels | `saas-resto-prod` | saas-resto-prod-admin.web.app | saas-resto-prod-menu.web.app | `flutter build web --dart-define=ENV=prod` |

Configurations : `lib/firebase_options_dev.dart` et `lib/firebase_options_prod.dart` (générées par
`flutterfire configure --out=…`). Toujours construire puis déployer vers le MÊME projet.

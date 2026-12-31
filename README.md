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

## Photos, offres et sécurité

- **Photo des produits** : UNE seule photo par produit ou article (fichier
  `companies/{c}/restaurants/{r}/products/{p}/photo`, remplacé à chaque envoi), réduite à
  1200 px, 2 Mo maximum, JPEG/PNG/WebP. Visible uniquement sur le menu (cartes produits et
  bandeau des offres, borne et QR code). Écriture réservée aux responsables (storage.rules).
- **Commandes** : aucune limite de nombre de commandes.
- **Offres promotionnelles** : prix promo + libellé + période (du/au). Le serveur applique
  le prix promo uniquement pendant la période (jour d'activité du pays) ; bandeau
  « Offres du moment » sur la borne et le menu QR code.
- **Sécurité** :
  - HTTPS obligatoire (HSTS), en-têtes anti-clickjacking, anti-sniffing, Permissions-Policy ;
    politique CSP en mode « rapport » (à durcir après vérification).
  - Données chiffrées en transit (TLS) et au repos (AES-256, géré par Google).
  - Règles Firestore et Storage : accès par rôle et par établissement, liens de photos contrôlés.
  - App Check (reCAPTCHA v3, Play Integrity) : clé passée par `--dart-define=RECAPTCHA_SITE_KEY=…`,
    contrôle côté serveur activé par `ENFORCE_APP_CHECK=true` dans `functions/.env.<projet>`.

## Super administrateur : cycle de vie des comptes clients

Menu « ⋮ » sur chaque entreprise (motif obligatoire, gardé dans le journal d'audit) :

| Action | Effet | Réversible |
|---|---|---|
| Suspendre | personnel déconnecté et bloqué, menus QR code et bornes « fermés » | oui (Réactiver) |
| Résilier l'abonnement | abonnement « Résilié », accès coupé comme une suspension | oui (Réactiver → abonnement actif) |
| Supprimer le compte | comptes du personnel, données personnelles et photos effacés ; nom commercial à retaper | **non** |

Les pièces comptables (commandes, paiements, tickets, statistiques, sessions de caisse, journal
d'audit) ne sont jamais effacées : conservation légale de 10 ans (droit comptable OHADA).
Un compte supprimé libère son identifiant fiscal.

## Tableau de bord : extraction Excel et PDF

Bouton « Extraire (Excel, PDF) » : période affichée ou période au choix (366 jours au plus).
Le fichier est produit par la Cloud Function `exportDashboard` (exceljs, pdfkit), dans la langue
de l'utilisateur : synthèse, chiffre d'affaires par jour (avec total), moyens de paiement, canaux,
produits vendus, sessions de caisse. Réservé à la direction et au gérant de l'établissement.
Dépendances : `npm --prefix functions install exceljs pdfkit@0.15.2` et
`npm --prefix functions install -D @types/pdfkit`.

## Comptes clients, coupons et parrainage

**Appli client (menu QR code et vente à emporter)** : bouton « Se connecter » / « Mon compte ».
- Connexion par **e-mail + mot de passe**, **téléphone (code SMS)** ou **Google** ; la commande
  **sans compte** reste possible (session anonyme). Créer un compte par e-mail garde les commandes
  déjà passées sur l'appareil.
- Un compte vaut pour **l'entreprise** (tous ses établissements).
- **Mon compte** : profil, code de parrainage à partager, coupons disponibles, historique des
  30 dernières commandes, déconnexion, suppression du compte (les commandes restent pour la
  comptabilité, sans nom ni coordonnées).
- **Code promo** dans le panier (client connecté) : réduction calculée par le serveur, TVA
  recalculée, réduction affichée sur le suivi de commande, la caisse et le ticket.
- Les bornes, l'écran public et la prise de commande par un serveur restent sans compte.

**Back-office**, onglets *Clients* et *Coupons* (lecture : direction et gérants ; actions :
administrateur et propriétaire) :
- Clients : recherche, commandes payées, montant dépensé, parrain ; offrir un coupon ;
  suspendre / rétablir les avantages (motif dans le journal d'audit).
- Coupons : pourcentage (avec plafond) ou montant fixe ; code public (ex. RAMADAN10) ou réservé
  à un client ; commande minimum, période, nombre d'utilisations total et par client ; activation.
- Parrainage : coupon de bienvenue pour le filleul à l'inscription, coupon pour le parrain quand la
  1re commande du filleul est payée (montant minimum et durée de validité réglables).

**Serveur** : fonctions `saveCustomerProfile`, `customerAccount`, `deleteCustomerAccount`,
`previewCoupon`, `saveCoupon`, `setCustomerStatus`, `saveLoyaltySettings`, déclencheur
`onOrderUpdated` (coupon rendu si la commande est annulée sans paiement, statistiques client et
récompense du parrain au paiement). Index : `firestore.indexes.json` (historique des commandes).

**Console Firebase, à faire sur chaque projet** : Authentication → Sign-in method → activer
*Email/Password*, *Phone* et *Google* ; Authentication → Settings → Authorized domains → ajouter
le domaine du menu (`saas-resto-<env>-menu.web.app`). Chaque SMS est facturé par Google : définir
une région SMS autorisée (Authentication → Settings → SMS region policy) limitée aux pays servis.

## Addition et pourboire

- **Émettre l'addition** (caisse, et onglet des commandes pour le serveur) : relevé à présenter au
  client avant le paiement — détail, réduction, TVA, déjà payé, reste à payer et suggestions de
  pourboire (5, 10, 15 % par défaut). Imprimable ; mention « n'est pas un ticket de caisse ».
  Chaque émission est numérotée et tracée (`issueBill`).
- **Pourboire à l'encaissement** (espèces ou mobile money) : boutons rapides ou montant libre,
  plafonné au montant de l'addition. Il est **hors chiffre d'affaires et hors TVA** : suivi à part
  sur la commande, le ticket (« dont pourboire », « Total payé »), la clôture de caisse (les
  pourboires en espèces sont attendus dans le tiroir), le tableau de bord et les extractions.
  En mobile money, le client est débité de l'addition + du pourboire.
- Réglage par établissement (onglet Établissements → fiche) : activer ou non le pourboire et
  choisir jusqu'à 4 pourcentages.

## Galaxie partenaire

- **Super administrateur → onglet « Galaxie partenaire »** : interrupteur d'activation, annuaire de
  tous les restaurants (adresse, ville, pays, téléphone, GPS), filtre par ville, lien vers le menu
  en ligne, inclusion / retrait d'une entreprise.
- **Clients** : bouton « Restaurants partenaires » dans le menu en ligne, et page d'accueil de
  l'appli client (lien sans établissement) : recherche, **filtre par ville**, itinéraire (Google
  Maps), appel, **commande en ligne** dans n'importe quel restaurant de la galaxie.
- Données publiques : `marketplace/{entreprise}_{établissement}`, tenues à jour par les
  déclencheurs `onRestaurantWritten` et `onCompanyUpdated` ; visibles seulement quand
  `platform/settings.marketplaceEnabled` est vrai, l'entreprise active et incluse, l'établissement
  ouvert. Rien de sensible n'y figure (ni chiffres, ni comptes).
- **Fiche de l'établissement** (onglet Établissements, icône ✎) : adresse, **ville**, téléphone,
  **position GPS** (copiée depuis Google Maps) — à renseigner pour apparaître dans le filtre et
  sur la carte.

## Commission de la plateforme (frais de service de l'éditeur)

- **Principe** : frais de service payés par le **client**, en plus de l'addition, **hors TVA et hors
  chiffre d'affaires** (comme le pourboire). Le restaurant les perçoit **avec le paiement qui solde la
  commande** et les reverse à l'éditeur sur demande.
- **Réglages** (super administrateur → onglet *Commissions*) : activation, pourcentage du total de la
  commande (après réduction), montant fixe **par devise** (ex. `GNF 1000, XOF 100`), affichage ou non
  dans le panier du client (toujours sur l'addition et le ticket), calendrier des demandes.
- **Exceptions par entreprise** (onglet *Entreprises* → ⋮ → *Commission particulière*) : réglage
  général, taux particulier ou exonération.
- **Partout, séparé des ressources du restaurant** : commande (`platformFee`), addition (« Frais de
  service plateforme », « TOTAL À PAYER »), ticket (« dont frais de service plateforme », « Total
  payé », mention « perçus pour le compte de l'éditeur »), caisse (attendus dans le tiroir s'ils sont
  en espèces), tableau de bord et extractions (« Commissions plateforme (dues à l'éditeur) »).
- **Registre** `commissions/{paiement}` : une ligne par paiement qui perçoit des frais ; statuts
  *À réclamer → Réclamée → Reversée*, ou *Abandonnée* (geste commercial, remboursement).
- **Reversements** `commission_remittances` : demandes par entreprise et par devise, créées à la main
  ou par le **calendrier** (chaque semaine ou chaque mois, fonction planifiée `scheduledRemittances`
  à 6 h UTC), avec échéance. L'entreprise voit ses demandes (onglet *Plateforme*) et **déclare son
  paiement** ; l'éditeur **confirme l'encaissement**. Les demandes en retard sont signalées.
- **Export** Excel / PDF : synthèse par entreprise et devise, transactions, demandes de reversement.

## Galaxie par pays, tchat, paiements par pays et chiffrement

- **Galaxie partenaire** : le client voit d'abord les restaurants de son pays (pays du restaurant
  d'où il vient, sinon de son navigateur). « En voyage ? » : il choisit le pays de son séjour ;
  son choix est retenu sur l'appareil, un bouton ramène aux restaurants de son pays.
- **Tchat restaurant ↔ client** : sur le suivi de commande (« Écrire au restaurant ») et côté
  personnel (icône Messages sur les commandes et à la caisse, avec le nombre de non-lus).
  Ouvert 7 jours après la commande (1 jour si annulée). Messages chiffrés, lus uniquement par
  les fonctions `sendOrderMessage` / `listOrderMessages`.
- **Paiements** : catalogue par pays (`functions/src/domain/paymentCatalog.ts`) : Orange Money,
  MTN MoMo, Moov Money, Wave, Free Money, Airtel Money, T-Money, Afrimoney et carte bancaire, via
  CinetPay, FedaPay, PayDunya, Paystack, Flutterwave. Couverture indicative : à confirmer avec
  chaque prestataire. Connecteurs PRÉPARÉS (`functions/src/payments/provider.ts`) : pour en
  activer un, (1) finaliser `initiate` et `parseNotification` avec sa documentation, (2) déposer
  ses accès (noms affichés dans l'onglet super admin « Paiements et sécurité »), (3) l'activer
  dans cet onglet. URL de notification : `paymentProviderWebhook/<id>` (ex. `/cinetpay`).
  Caisse : boutons « Mobile money » et « Carte bancaire » (lien de paiement sécurisé). Client :
  « Payer en ligne » sur le suivi de commande. Émulateurs : tout est simulé.
- **Chiffrement** : AES-256-GCM (`functions/src/lib/crypto.ts`), clé dans Secret Manager
  (`DATA_ENCRYPTION_KEY`, 32 octets base64) — messages, e-mail/téléphone des clients (version
  masquée affichée, « Voir les coordonnées » journalisé), numéros mobile money, réponses des
  prestataires. Créer la clé AVANT le déploiement :
  `openssl rand -base64 32 | firebase functions:secrets:set DATA_ENCRYPTION_KEY --project <projet> --data-file=-`.
  Émulateurs : fichier `functions/.secret.local` (jamais versionné). Après le premier
  déploiement : bouton « Chiffrer les données déjà enregistrées » (super admin).

## Identifiants, mots de passe et comptes marchands des restaurants

- **Identifiants** (`setUserCredentials`) : le super admin modifie les comptes des entreprises
  (menu ⋮ d'une entreprise → « Comptes et mots de passe ») ; l'administrateur modifie toute son
  entreprise, le propriétaire tout sauf les administrateurs, le gérant ses serveurs/cuisiniers/
  caissiers (onglet Employés → icône). Employé sans e-mail : identifiant (ex. `awa.cuisine`) +
  mot de passe provisoire, à changer à la première connexion. Les sessions ouvertes sont fermées
  après un changement. Le mot de passe n'est jamais stocké ni journalisé par la plateforme.
- **Comptes marchands** (onglet « Encaissement en ligne ») : chaque établissement raccorde son
  compte Orange Money (Web Payment), Wave (Checkout) ou MTN MoMo (Collection). Clés chiffrées
  (collection `merchant_accounts`, illisible par les applications). Un compte n'est utilisé
  qu'après un « Tester la connexion » réussi ; il passe avant les agrégateurs de la plateforme.
  Notifications : `paymentProviderWebhook/<opérateur>/<entreprise>/<établissement>[/<paiement>]`
  (Wave : adresse affichée dans l'onglet, à déclarer dans le portail Wave Business). Un paiement
  n'est validé qu'après vérification du statut auprès de l'opérateur (ou signature Wave) ;
  bouton « Vérifier le paiement » à la caisse et côté client.
  Connecteurs écrits d'après les documentations publiques : à valider en mode test avec les
  accès de chaque opérateur avant la production. Variable facultative `CLIENT_APP_URL` dans
  `functions/.env.<projet>` (retour du client après paiement).

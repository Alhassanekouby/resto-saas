#!/bin/bash
# Enregistre TOUT le projet Resto SaaS dans un dossier du Mac :
#   ~/Downloads/Resto-SaaS/AAAA-MM-JJ/  (dossier Téléchargements, sur le disque du Mac, hors iCloud)
#     01-Code               code complet (zip) + historique Git (bundle)
#     02-Applis-web         sites prêts à déployer (prod et dev), back-office et menu
#     03-Applis-Android     fichiers Play Store (.aab) et d'installation directe (.apk)
#     04-Kit-stores         scripts, icônes, bannières pour les stores
#     05-Documents          dossier technique, manuels, guide de publication (PDF)
#     06-Secrets-chiffres   clés et mots de passe techniques, dans une image disque chiffrée
#     LISEZ-MOI.txt         contenu et marche à suivre
#
#   bash tout-enregistrer.sh                # version 1.0.0, build 1
#   bash tout-enregistrer.sh 1.0.0 2        # autre numéro de version / build
#
# Durée : 30 à 60 minutes (8 constructions). L'App Store (.ipa) viendra plus tard,
# quand l'équipe Apple Developer sera active.
set -uo pipefail

REPO="$HOME/develop/resto-saas"
VERSION="${1:-1.0.0}"
BUILD="${2:-1}"
DATE="$(date +%Y-%m-%d)"
DEST="$HOME/Downloads/Resto-SaaS/$DATE"   # Téléchargements : disque du Mac, hors iCloud
DOCS_ZIP="$HOME/Downloads/documents-resto-saas.zip"
RECAPTCHA=()
[ -n "${RECAPTCHA_SITE_KEY:-}" ] && RECAPTCHA=(--dart-define=RECAPTCHA_SITE_KEY="$RECAPTCHA_SITE_KEY")
FAILED=()

step() { echo; echo "=== $* ==="; }
fail() { echo "   ÉCHEC : $*"; FAILED+=("$*"); }

[ -d "$REPO/.git" ] || { echo "Projet introuvable : $REPO" >&2; exit 1; }
mkdir -p "$DEST"/{01-Code,02-Applis-web/prod,02-Applis-web/dev,03-Applis-Android,04-Kit-stores,05-Documents,06-Secrets-chiffres}
cd "$REPO"

# ---------------------------------------------------------------------------
step "1/7 GitHub : enregistrer les dernières modifications"
# Fichiers qui ne doivent JAMAIS partir sur GitHub.
grep -q "key.properties" .gitignore 2>/dev/null || printf '\n# Signature Android (jamais sur GitHub)\n**/android/key.properties\n*.jks\n*.keystore\n' >> .gitignore
grep -q "secret.local" .gitignore 2>/dev/null || printf '\n*.secret.local\n' >> .gitignore
git add -A
LEAK="$(git diff --cached --name-only | grep -E "key\.properties$|\.jks$|\.keystore$|secret\.local$|service-account|adminsdk|\.p8$|\.p12$" || true)"
if [ -n "$LEAK" ]; then
  git reset -q
  echo "ARRÊT : ces fichiers secrets allaient partir sur GitHub :"; echo "$LEAK"
  echo "Rien n'a été envoyé. Prévenez-moi avec une capture."; exit 1
fi
if git diff --cached --quiet; then
  echo "Rien de nouveau à enregistrer sur GitHub."
else
  git status --short | head -40
  read -r -p "Enregistrer ces fichiers sur GitHub (commit + push) ? (o/n) " OK
  if [ "$OK" = "o" ] || [ "$OK" = "O" ]; then
    git commit -qm "Applis mobiles : appli client téléphone (scan QR), Android et iPhone préparés, icônes, pages légales" \
      && git push -q origin main && echo "Envoyé sur GitHub." || fail "envoi GitHub"
  else
    git reset -q; echo "GitHub non modifié (les fichiers restent sur le Mac)."
  fi
fi

# ---------------------------------------------------------------------------
step "2/7 Code complet et historique"
zip -rq "$DEST/01-Code/resto-saas-code.zip" . \
  -x "*/node_modules/*" "node_modules/*" "*/build/*" "*/.dart_tool/*" "*/.gradle/*" "*/Pods/*" \
  -x "*/.idea/*" "*.DS_Store" "functions/lib/*" "*/coverage/*" "*.zip" "*/.firebase/*" "*debug.log" \
  -x "*.secret.local" "*/.secret.local" ".env" "*/.env" "*service-account*.json" "*-firebase-adminsdk-*.json" \
  -x "*.jks" "*.keystore" "*/key.properties" "*.p12" "*.p8" "*.mobileprovision" \
  || fail "zip du code"
git bundle create "$DEST/01-Code/resto-saas.bundle" --all >/dev/null 2>&1 || fail "historique Git"
if unzip -Z1 "$DEST/01-Code/resto-saas-code.zip" | grep -qE "key\.properties$|\.jks$|secret\.local$|adminsdk"; then
  rm -f "$DEST/01-Code/resto-saas-code.zip"; fail "un fichier secret était dans le zip du code : zip supprimé"
fi

# ---------------------------------------------------------------------------
build_web() { # $1 = staff|client  $2 = prod|dev
  local app="$1" env="$2" dir defines=()
  if [ "$app" = "staff" ]; then dir="apps/staff"; else dir="apps/client_web"; fi
  if [ "$env" = "prod" ]; then
    defines+=(--dart-define=ENV=prod)
    [ "$app" = "staff" ] && defines+=(--dart-define=CLIENT_APP_URL=https://saas-resto-prod-menu.web.app)
  else
    [ "$app" = "staff" ] && defines+=(--dart-define=CLIENT_APP_URL=https://saas-resto-dev-menu.web.app)
  fi
  echo "-- $app ($env)"
  (cd "$dir" && flutter build web --release --no-wasm-dry-run ${defines[@]+"${defines[@]}"} ${RECAPTCHA[@]+"${RECAPTCHA[@]}"} >/dev/null) \
    || { fail "site $app $env"; return; }
  local name; [ "$app" = "staff" ] && name="back-office" || name="menu-client"
  (cd "$dir/build/web" && zip -qr "$DEST/02-Applis-web/$env/$name-$env.zip" .) || fail "zip site $app $env"
}
step "3/7 Applis web (dev puis prod)"
build_web staff dev; build_web client dev
build_web staff prod; build_web client prod   # en dernier : build/web = prod, prêt pour firebase deploy

# ---------------------------------------------------------------------------
build_android() { # $1 = staff|client
  local app="$1" dir defines=(--dart-define=ENV=prod) name
  if [ "$app" = "staff" ]; then
    dir="apps/staff"; name="mon-restoran-pro"
    defines+=(--dart-define=CLIENT_APP_URL=https://saas-resto-prod-menu.web.app)
  else
    dir="apps/client_web"; name="restoran-client"
  fi
  [ -f "$dir/android/key.properties" ] || { fail "Android $app : lancer d'abord preparer-stores.sh $app"; return; }
  echo "-- $app : fichier Play Store (.aab)"
  (cd "$dir" && flutter build appbundle --release --build-name="$VERSION" --build-number="$BUILD" ${defines[@]+"${defines[@]}"} ${RECAPTCHA[@]+"${RECAPTCHA[@]}"} >/dev/null) \
    && cp "$dir/build/app/outputs/bundle/release/app-release.aab" "$DEST/03-Applis-Android/$name-$VERSION-$BUILD.aab" \
    || fail "Android $app .aab"
  echo "-- $app : fichier d'installation directe (.apk)"
  (cd "$dir" && flutter build apk --release --build-name="$VERSION" --build-number="$BUILD" ${defines[@]+"${defines[@]}"} ${RECAPTCHA[@]+"${RECAPTCHA[@]}"} >/dev/null) \
    && cp "$dir/build/app/outputs/flutter-apk/app-release.apk" "$DEST/03-Applis-Android/$name-$VERSION-$BUILD.apk" \
    || fail "Android $app .apk"
}
step "4/7 Applis Android (version $VERSION, build $BUILD)"
build_android staff; build_android client

# ---------------------------------------------------------------------------
step "5/7 Kit des stores et documents"
cp -R stores/. "$DEST/04-Kit-stores/" 2>/dev/null || fail "kit des stores"
if [ -f "$DOCS_ZIP" ]; then
  unzip -qo "$DOCS_ZIP" -d "$DEST/05-Documents/tmp" && mv "$DEST/05-Documents/tmp/Documents/"* "$DEST/05-Documents/" && rm -rf "$DEST/05-Documents/tmp"
else
  echo "   documents-resto-saas.zip absent des Téléchargements : copiez les PDF dans 05-Documents."
fi

# ---------------------------------------------------------------------------
step "6/7 Secrets dans une image disque chiffrée"
echo "Choisissez un mot de passe SOLIDE pour l'image (et notez-le dans votre gestionnaire de mots de passe)."
STAGE="$(mktemp -d)"
cp -R "$HOME/secrets" "$STAGE/secrets" 2>/dev/null || echo "   ~/secrets introuvable."
mkdir -p "$STAGE/key-properties"
cp apps/staff/android/key.properties "$STAGE/key-properties/staff-key.properties" 2>/dev/null || true
cp apps/client_web/android/key.properties "$STAGE/key-properties/client-key.properties" 2>/dev/null || true
cp functions/.secret.local "$STAGE/functions-secret.local" 2>/dev/null || true
hdiutil create -encryption AES-256 -fs HFS+ -volname "Resto SaaS secrets" \
  -srcfolder "$STAGE" "$DEST/06-Secrets-chiffres/resto-saas-secrets.dmg" || fail "image chiffrée des secrets"
rm -rf "$STAGE"

# ---------------------------------------------------------------------------
step "7/7 LISEZ-MOI"
cat > "$DEST/LISEZ-MOI.txt" <<EOF
Resto SaaS — sauvegarde du $DATE (version $VERSION, build $BUILD)
====================================================================
01-Code
  resto-saas-code.zip : tout le code (applis, fonctions serveur, règles, tests, réglages Android/iPhone).
  resto-saas.bundle   : dépôt Git complet. Restaurer : git clone resto-saas.bundle resto-saas
02-Applis-web
  prod/ et dev/ : contenu des sites back-office et menu client, tels que construits ce jour.
  Pour déployer : firebase deploy --only hosting --project saas-resto-prod (depuis le projet).
03-Applis-Android
  *.aab : à envoyer dans la Play Console (Mon Rest'Or An Pro, Rest'Or An Client).
  *.apk : à installer directement sur un téléphone Android pour tester.
04-Kit-stores
  preparer-stores.sh, construire-stores.sh, icônes et bannières.
  App Store : quand l'équipe Apple Developer est active, choisir l'équipe dans Xcode puis
  bash construire-stores.sh staff $VERSION $BUILD (idem client) pour produire les .ipa.
05-Documents
  Dossier technique, manuels Back-office et Appli client, guide de publication.
06-Secrets-chiffres
  resto-saas-secrets.dmg : clés de chiffrement, comptes de service, clés de signature Android
  et leurs mots de passe. S'ouvre par double-clic avec le mot de passe choisi.
  SANS les clés Android, impossible de publier des mises à jour sur le Play Store :
  copier ce dossier complet sur une clé USB ou un disque externe, en plus du Mac.
EOF

echo
echo "Sauvegarde terminée : $DEST"
du -sh "$DEST"/* 2>/dev/null
if [ ${#FAILED[@]} -gt 0 ]; then
  echo; echo "À revoir :"; printf ' - %s\n' "${FAILED[@]}"
fi
open "$DEST"

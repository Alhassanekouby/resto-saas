#!/bin/bash
# Construit les fichiers à envoyer aux stores (version production).
#
#   bash construire-stores.sh staff  [numéro de version] [numéro de build]
#   bash construire-stores.sh client [numéro de version] [numéro de build]
#   ex. : bash construire-stores.sh staff 1.0.0 1
#
# Résultat :
#   Play Store : build/app/outputs/bundle/release/app-release.aab
#   App Store  : build/ios/ipa/*.ipa  (à envoyer avec l'appli « Transporter »)
# Le numéro de build doit augmenter à chaque envoi (1, 2, 3…).
set -euo pipefail

REPO="$HOME/develop/resto-saas"
APP="${1:-}"
VERSION="${2:-1.0.0}"
BUILD="${3:-1}"
RECAPTCHA="${RECAPTCHA_SITE_KEY:-}"

case "$APP" in
  staff)  DIR="$REPO/apps/staff"
          DEFINES=(--dart-define=ENV=prod --dart-define=CLIENT_APP_URL=https://saas-resto-prod-menu.web.app) ;;
  client) DIR="$REPO/apps/client_web"
          DEFINES=(--dart-define=ENV=prod) ;;
  *) echo "Usage : bash construire-stores.sh staff|client [version] [build]" >&2; exit 1 ;;
esac
[ -n "$RECAPTCHA" ] && DEFINES+=(--dart-define=RECAPTCHA_SITE_KEY="$RECAPTCHA")

cd "$DIR"
[ -f android/key.properties ] || { echo "Lancez d'abord preparer-stores.sh $APP" >&2; exit 1; }

echo "=== Android (Play Store) — version $VERSION ($BUILD) ==="
flutter build appbundle --release --build-name="$VERSION" --build-number="$BUILD" "${DEFINES[@]}"

echo "=== iPhone (App Store) — version $VERSION ($BUILD) ==="
# CocoaPods seulement s'il est installé et que le projet en a encore besoin ;
# sinon Flutter utilise Swift Package Manager (intégré à Xcode).
if command -v pod >/dev/null 2>&1 && [ -f ios/Podfile ]; then
  (cd ios && pod install --repo-update >/dev/null)
fi
flutter build ipa --release --build-name="$VERSION" --build-number="$BUILD" "${DEFINES[@]}"

echo
echo "Fichiers prêts :"
ls -lh build/app/outputs/bundle/release/app-release.aab
ls -lh build/ios/ipa/*.ipa
echo
echo "Play Store : Play Console > votre appli > Tests internes > Créer une version > importer le .aab"
echo "App Store  : ouvrir l'appli Transporter, se connecter avec le compte Apple, glisser le .ipa"

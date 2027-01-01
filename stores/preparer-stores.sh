#!/bin/bash
# Prépare une appli Flutter pour l'App Store et le Play Store (Mac Intel).
#
#   bash preparer-stores.sh staff     # back-office « Mon Rest'Or An Pro »
#   bash preparer-stores.sh client    # appli client
#
# Ce que fait le script, sans toucher au code des écrans :
#   1. sauvegarde les fichiers firebase_options*.dart ;
#   2. ajoute les dossiers android/ et ios/ s'ils manquent ;
#   3. règle le nom affiché, l'identifiant de l'appli, les versions minimales,
#      les autorisations (Internet, caméra, photos) ;
#   4. ajoute les paquets nécessaires et génère les icônes ;
#   5. crée la clé de signature Android (dans ~/secrets/android) et la branche ;
#   6. lance « flutterfire configure » (dev puis prod) pour Android et iPhone ;
#   7. affiche les empreintes SHA à déclarer dans Firebase.
#
# Il peut être relancé : ce qui est déjà fait est laissé tel quel.
set -euo pipefail

# ---------------------------------------------------------------------------
# Réglages : à vérifier AVANT le premier lancement. L'identifiant (BUNDLE_ID)
# ne pourra plus être changé une fois l'appli publiée.
# ---------------------------------------------------------------------------
STAFF_NAME="Mon Rest'Or An Pro"
STAFF_ID="com.monrestoran.pro"
CLIENT_NAME="Rest'Or An Client"
CLIENT_ID="com.monrestoran.client"
REPO="$HOME/develop/resto-saas"
ICONS_DIR="$(cd "$(dirname "$0")" && pwd)/icons"
IOS_MIN="15.0"
ANDROID_MIN_SDK="23"
# ---------------------------------------------------------------------------

APP="${1:-}"
case "$APP" in
  staff)  DIR="$REPO/apps/staff";      NAME="$STAFF_NAME";  ID="$STAFF_ID";  ICON="icone-back-office" ;;
  client) DIR="$REPO/apps/client_web"; NAME="$CLIENT_NAME"; ID="$CLIENT_ID"; ICON="icone-client" ;;
  *) echo "Usage : bash preparer-stores.sh staff|client" >&2; exit 1 ;;
esac

step() { echo; echo "=== $* ==="; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "Outil manquant : $1 — $2" >&2; exit 1; }; }

step "0. Vérification des outils"
need flutter "installer Flutter"
need python3 "installer les outils de ligne de commande Xcode : xcode-select --install"
need keytool "installer Java 17 (Android Studio l'inclut) et l'ajouter au PATH"
# Composants iPhone : Swift Package Manager (intégré à Xcode) ; CocoaPods
# n'est plus nécessaire. Sans effet si c'est déjà activé.
flutter config --enable-swift-package-manager >/dev/null
command -v pod >/dev/null 2>&1 || echo "CocoaPods absent : les composants iPhone passeront par Swift Package Manager."
[ -d "/Applications/Xcode.app" ] || echo "Attention : Xcode n'est pas installé (nécessaire pour l'App Store)."
command -v flutterfire >/dev/null 2>&1 || {
  echo "Installation de FlutterFire CLI…"
  dart pub global activate flutterfire_cli
  export PATH="$PATH:$HOME/.pub-cache/bin"
}
cd "$DIR"
PROJECT_NAME="$(grep -E '^name:' pubspec.yaml | awk '{print $2}')"
echo "Appli : $APP ($PROJECT_NAME) — nom « $NAME » — identifiant $ID"

step "1. Sauvegarde des fichiers Firebase"
BACKUP="$HOME/Sauvegardes/firebase-options-$APP-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp lib/firebase_options*.dart "$BACKUP/" 2>/dev/null || true
echo "Copie dans $BACKUP"

step "2. Dossiers Android et iPhone"
PLATFORMS=""
[ -d android ] || PLATFORMS="android"
[ -d ios ] || PLATFORMS="${PLATFORMS:+$PLATFORMS,}ios"
if [ -n "$PLATFORMS" ]; then
  ORG="${ID%.*}"
  flutter create --platforms="$PLATFORMS" --org "$ORG" --project-name "$PROJECT_NAME" .
else
  echo "android/ et ios/ existent déjà."
fi

step "3. Nom, identifiant, versions minimales, autorisations"
APP_NAME="$NAME" APP_ID="$ID" IOS_MIN="$IOS_MIN" MIN_SDK="$ANDROID_MIN_SDK" APP_KIND="$APP" python3 - <<'PY'
import os, re, pathlib, plistlib
name, app_id = os.environ['APP_NAME'], os.environ['APP_ID']
ios_min, min_sdk, kind = os.environ['IOS_MIN'], os.environ['MIN_SDK'], os.environ['APP_KIND']

# --- Android ---
gradle = next((p for p in [pathlib.Path('android/app/build.gradle.kts'), pathlib.Path('android/app/build.gradle')] if p.exists()), None)
if gradle:
    s = gradle.read_text()
    s = re.sub(r'applicationId\s*=?\s*"[^"]*"', f'applicationId = "{app_id}"' if gradle.suffix == '.kts' else f'applicationId "{app_id}"', s)
    s = re.sub(r'minSdk(Version)?\s*=?\s*(flutter\.minSdkVersion|\d+)', f'minSdk = {min_sdk}' if gradle.suffix == '.kts' else f'minSdkVersion {min_sdk}', s)
    gradle.write_text(s)
    print('Android : identifiant et minSdk réglés dans', gradle)
values = pathlib.Path('android/app/src/main/res/values'); values.mkdir(parents=True, exist_ok=True)
strings = values / 'strings.xml'
escaped = name.replace('&', '&amp;').replace("'", "\\'").replace('<', '&lt;')
if strings.exists() and 'name="app_name"' in strings.read_text():
    strings.write_text(re.sub(r'<string name="app_name">.*?</string>', f'<string name="app_name">{escaped}</string>', strings.read_text()))
elif strings.exists():
    strings.write_text(strings.read_text().replace('</resources>', f'    <string name="app_name">{escaped}</string>\n</resources>'))
else:
    strings.write_text(f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">{escaped}</string>\n</resources>\n')
manifest = pathlib.Path('android/app/src/main/AndroidManifest.xml')
m = manifest.read_text()
m = re.sub(r'android:label="[^"]*"', 'android:label="@string/app_name"', m)
perms = ['android.permission.INTERNET'] + (['android.permission.CAMERA'] if kind == 'client' else [])
for perm in perms:
    if perm not in m:
        m = m.replace('<application', f'<uses-permission android:name="{perm}"/>\n    <application', 1)
manifest.write_text(m)
print('Android : nom affiché et autorisations réglés')

# --- iPhone ---
plist_path = pathlib.Path('ios/Runner/Info.plist')
with plist_path.open('rb') as f:
    plist = plistlib.load(f)
plist['CFBundleDisplayName'] = name
plist['ITSAppUsesNonExemptEncryption'] = False   # chiffrement standard (HTTPS) seulement
if kind == 'client':
    plist['NSCameraUsageDescription'] = 'La caméra sert à scanner le QR code de votre table pour ouvrir le menu.'
else:
    plist['NSCameraUsageDescription'] = 'La caméra sert à photographier les produits du menu.'
    plist['NSPhotoLibraryUsageDescription'] = 'Vos photos servent à illustrer les produits du menu.'
with plist_path.open('wb') as f:
    plistlib.dump(plist, f)
pbx = pathlib.Path('ios/Runner.xcodeproj/project.pbxproj')
p = pbx.read_text()
# Identifiant de l'appli (pas celui des tests).
p = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = (?![^;]*RunnerTests)[^;]*;', f'PRODUCT_BUNDLE_IDENTIFIER = {app_id};', p)
p = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = [^;]*RunnerTests;', f'PRODUCT_BUNDLE_IDENTIFIER = {app_id}.RunnerTests;', p)
p = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', f'IPHONEOS_DEPLOYMENT_TARGET = {ios_min};', p)
pbx.write_text(p)
podfile = pathlib.Path('ios/Podfile')
if podfile.exists():
    pf = podfile.read_text()
    pf = re.sub(r"^#?\s*platform :ios, '[0-9.]+'", f"platform :ios, '{ios_min}'", pf, flags=re.M)
    podfile.write_text(pf)
print('iPhone : nom, identifiant, iOS', ios_min, 'et autorisations réglés')
PY

step "4. Paquets et icônes"
if [ "$APP" = "client" ]; then
  flutter pub add shared_preferences url_launcher mobile_scanner
fi
flutter pub add --dev 'flutter_launcher_icons:^0.14.4'
mkdir -p assets/icon
cp "$ICONS_DIR/$ICON.png" assets/icon/icone.png
cp "$ICONS_DIR/$ICON-premier-plan.png" assets/icon/icone-premier-plan.png
if [ "$APP" = "staff" ]; then BG="#1565C0"; else BG="#0B6E4F"; fi
cat > flutter_launcher_icons.yaml <<YAML
flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/icon/icone.png"
  remove_alpha_ios: true
  adaptive_icon_background: "$BG"
  adaptive_icon_foreground: "assets/icon/icone-premier-plan.png"
  min_sdk_android: $ANDROID_MIN_SDK
  web:
    generate: true
    image_path: "assets/icon/icone.png"
    background_color: "$BG"
    theme_color: "$BG"
YAML
dart run flutter_launcher_icons

step "5. Clé de signature Android (gardée dans ~/secrets/android)"
KEYDIR="$HOME/secrets/android"
KEYSTORE="$KEYDIR/$APP-upload.jks"
mkdir -p "$KEYDIR" && chmod 700 "$KEYDIR"
if [ ! -f "$KEYSTORE" ]; then
  echo "Choisissez un mot de passe solide pour la clé (au moins 8 caractères)."
  echo "Notez-le dans votre gestionnaire de mots de passe : sans lui, plus de mises à jour possibles."
  keytool -genkeypair -v -keystore "$KEYSTORE" -storetype JKS -keyalg RSA -keysize 2048 \
    -validity 10000 -alias upload -dname "CN=$NAME, O=$NAME, C=GN"
  chmod 600 "$KEYSTORE"
fi
if [ ! -f android/key.properties ]; then
  read -r -s -p "Mot de passe de la clé de signature (saisi à l'étape précédente) : " KEYPASS; echo
  umask 077
  printf 'storePassword=%s\nkeyPassword=%s\nkeyAlias=upload\nstoreFile=%s\n' "$KEYPASS" "$KEYPASS" "$KEYSTORE" > android/key.properties
  unset KEYPASS
fi
grep -qx "key.properties" android/.gitignore 2>/dev/null || echo "key.properties" >> android/.gitignore
grep -q "android/key.properties" "$REPO/.gitignore" 2>/dev/null || printf '\n# Signature Android (jamais sur GitHub)\n**/android/key.properties\n*.jks\n*.keystore\n' >> "$REPO/.gitignore"
python3 - <<'PY'
import pathlib, re
kts = pathlib.Path('android/app/build.gradle.kts')
groovy = pathlib.Path('android/app/build.gradle')
if kts.exists():
    s = kts.read_text()
    if 'key.properties' not in s:
        imports = 'import java.util.Properties\nimport java.io.FileInputStream\n\n'
        loader = ('\n// Clé de signature : android/key.properties (jamais sur GitHub).\n'
                  'val keystoreProperties = Properties().apply {\n'
                  '    val f = rootProject.file("key.properties")\n'
                  '    if (f.exists()) load(FileInputStream(f))\n}\n')
        # Le bloc plugins { } doit rester la première instruction du fichier.
        m = re.search(r'plugins\s*\{.*?\n\}\n', s, flags=re.S)
        if m:
            s = s[:m.end()] + loader + s[m.end():]
        else:
            s = loader + s
        s = imports + s
        s = s.replace('android {', 'android {\n    signingConfigs {\n        create("release") {\n'
                      '            keyAlias = keystoreProperties["keyAlias"] as String?\n'
                      '            keyPassword = keystoreProperties["keyPassword"] as String?\n'
                      '            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }\n'
                      '            storePassword = keystoreProperties["storePassword"] as String?\n'
                      '        }\n    }', 1)
        s = s.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
        kts.write_text(s)
        print('Signature branchée dans build.gradle.kts')
    else:
        print('Signature déjà branchée.')
elif groovy.exists():
    s = groovy.read_text()
    if 'key.properties' not in s:
        header = ('def keystoreProperties = new Properties()\n'
                  'def keystorePropertiesFile = rootProject.file("key.properties")\n'
                  'if (keystorePropertiesFile.exists()) { keystoreProperties.load(new FileInputStream(keystorePropertiesFile)) }\n\n')
        s = s.replace('android {', header + 'android {\n    signingConfigs {\n        release {\n'
                      '            keyAlias keystoreProperties["keyAlias"]\n            keyPassword keystoreProperties["keyPassword"]\n'
                      '            storeFile keystoreProperties["storeFile"] ? file(keystoreProperties["storeFile"]) : null\n'
                      '            storePassword keystoreProperties["storePassword"]\n        }\n    }', 1)
        s = s.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release')
        groovy.write_text(s)
        print('Signature branchée dans build.gradle')
PY

step "6. Firebase pour Android et iPhone (dev puis prod)"
echo "Pour chaque projet, FlutterFire va poser des questions :"
echo "  - plateformes : garder android, ios et web cochés ;"
echo "  - appli web : choisir l'appli web EXISTANTE (ne pas en créer une nouvelle)."
DEV_OUT="lib/firebase_options_dev.dart"; [ -f "$DEV_OUT" ] || DEV_OUT="lib/firebase_options.dart"
flutterfire configure --project=saas-resto-dev --out="$DEV_OUT" --platforms=android,ios,web \
  --android-package-name="$ID" --ios-bundle-id="$ID"
# Prod en dernier : les fichiers google-services.json et GoogleService-Info.plist
# restent ceux de la production (versions publiées dans les stores).
flutterfire configure --project=saas-resto-prod --out=lib/firebase_options_prod.dart --platforms=android,ios,web \
  --android-package-name="$ID" --ios-bundle-id="$ID"

if [ "$APP" = "client" ] && [ -f ios/Runner/GoogleService-Info.plist ]; then
  # Connexion Google et vérification par SMS sur iPhone : schémas d'URL requis.
  python3 - <<'PY'
import plistlib, pathlib
g = plistlib.load(open('ios/Runner/GoogleService-Info.plist', 'rb'))
schemes = []
if g.get('REVERSED_CLIENT_ID'): schemes.append(g['REVERSED_CLIENT_ID'])
if g.get('GOOGLE_APP_ID'): schemes.append('app-' + g['GOOGLE_APP_ID'].replace(':', '-'))
p = pathlib.Path('ios/Runner/Info.plist')
info = plistlib.load(p.open('rb'))
types = info.get('CFBundleURLTypes', [])
known = {s for t in types for s in t.get('CFBundleURLSchemes', [])}
for s in schemes:
    if s not in known:
        types.append({'CFBundleTypeRole': 'Editor', 'CFBundleURLSchemes': [s]})
info['CFBundleURLTypes'] = types
plistlib.dump(info, p.open('wb'))
print('iPhone : schémas d\'URL Google et SMS ajoutés')
PY
fi

step "7. Empreintes à déclarer dans Firebase (connexion Google et SMS sur Android)"
echo "Firebase > Paramètres du projet > Vos applications > appli Android $ID > Ajouter une empreinte"
keytool -list -v -keystore "$KEYSTORE" -alias upload 2>/dev/null | grep -E "SHA1|SHA256" || \
  echo "(saisissez le mot de passe de la clé pour afficher les empreintes)"
echo "Ajoutez aussi l'empreinte SHA-256 de la « clé de signature d'application » affichée"
echo "par la Play Console (Intégrité de l'appli) après le premier envoi."

step "Terminé pour $APP"
echo "Étape suivante : ouvrir ios/Runner.xcworkspace dans Xcode une fois pour choisir l'équipe"
echo "(Runner > Signing & Capabilities > Team), puis lancer construire-stores.sh $APP."

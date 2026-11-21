#!/bin/zsh
# Genera dist/Marcus-sandbox.app: el mismo bundle que build-dmg.sh, pero
# firmado (ad hoc) con Resources/Marcus.entitlements —App Sandbox— y con el
# bundle id com.cubakumori.marcus.test, para medir qué funciona en sandbox
# sin tocar el Marcus real (contenedor, preferencias y estado aparte:
# ~/Library/Containers/com.cubakumori.marcus.test).
#
# Uso:  scripts/build-sandboxed.sh
#
# Es un bundle de prueba, no distribuible. Las acciones de Atajos no se
# ejecutan con firma ad hoc (ROADMAP). Para empezar de cero, borrar el
# contenedor: rm -rf ~/Library/Containers/com.cubakumori.marcus.test

set -euo pipefail

cd "$(dirname "$0")/.."

BASE="dist/Marcus.app"
APP="dist/Marcus-sandbox.app"
BUNDLE_ID="com.cubakumori.marcus.test"
ENTITLEMENTS="Resources/Marcus.entitlements"

# El bundle normal se construye con el script de siempre (sin .dmg) y se
# retira al acabar si no estaba ya: no deja dos Marcus sueltos en dist/.
HAD_BASE=0
[ -d "$BASE" ] && HAD_BASE=1
MARCUS_SKIP_DMG=1 scripts/build-dmg.sh

echo "==> Ensamblando ${APP} (${BUNDLE_ID})"
rm -rf "$APP"
ditto "$BASE" "$APP"
[ "$HAD_BASE" = 1 ] || rm -rf "$BASE"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${BUNDLE_ID}" "$APP/Contents/Info.plist"

echo "==> Firmando (ad hoc) con sandbox"
plutil -lint "$ENTITLEMENTS" > /dev/null
codesign --force --sign - --identifier "$BUNDLE_ID" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --strict "$APP"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -p - | grep -q '"com.apple.security.app-sandbox" => true' \
  || { echo "La firma no lleva el entitlement de sandbox"; exit 1; }

echo ""
echo "Listo:"
echo "  ${APP}   — abrir con: open -n -a \"\$PWD/${APP}\" documento.md"
echo "  Contenedor: ~/Library/Containers/${BUNDLE_ID}/Data"

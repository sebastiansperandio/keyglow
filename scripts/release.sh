#!/usr/bin/env bash
# Arma una versión publicable de Keyglow: binario universal (Apple Silicon + Intel),
# firmado con Developer ID, notarizado por Apple y listo para descargar.
#
#   scripts/release.sh                  # firma y notariza (perfil "keyglow-notary")
#   NOTARIZE=0 scripts/release.sh       # solo compila y firma
#
# Requisitos: un certificado "Developer ID Application" en el llavero y, para notarizar,
# credenciales guardadas con:
#   xcrun notarytool store-credentials keyglow-notary --apple-id <tu Apple ID> --team-id <TEAM ID>
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
PROFILE="${KEYGLOW_NOTARY_PROFILE:-keyglow-notary}"
IDENTITY="${KEYGLOW_RELEASE_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -nE 's/.*[0-9A-F]{40} "(Developer ID Application: [^"]+)".*/\1/p' | head -1)}"
[[ -n "$IDENTITY" ]] || { echo "✗ No hay un certificado 'Developer ID Application' en el llavero."; exit 1; }

echo "→ Compilando Keyglow $VERSION (universal)…"
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}" --product Keyglow
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Keyglow"

OUT="build/release.noindex"   # .noindex: fuera de Spotlight
APP="$OUT/Keyglow.app"
ZIP="$OUT/Keyglow-$VERSION.zip"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Keyglow"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Themes "$APP/Contents/Resources/Themes"

echo "→ Firmando con Developer ID…"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"

ditto -c -k --keepParent "$APP" "$ZIP"
if [[ "${NOTARIZE:-1}" == "1" ]]; then
    echo "→ Notarizando (puede tardar unos minutos)…"
    xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$APP"
    rm "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    spctl --assess --type execute --verbose "$APP"
fi

lipo -archs "$APP/Contents/MacOS/Keyglow"
echo "✓ $ZIP"

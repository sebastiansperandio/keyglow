#!/usr/bin/env bash
# Compila Keyglow y arma build/Keyglow.app (firmado ad hoc para uso local).
#   scripts/build-app.sh           # release
#   scripts/build-app.sh debug
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
swift build -c "$CONFIG" --product Keyglow
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/Keyglow.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Keyglow" "$APP/Contents/MacOS/Keyglow"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Identidad propia para desarrollo: así no se mezcla con la versión instalada
# (macOS guarda el permiso de Monitorización de entrada por identificador).
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.keyglow.dev" \
    -c "Set :CFBundleName Keyglow Dev" -c "Set :CFBundleDisplayName Keyglow Dev" "$PLIST"

# Que Spotlight no indexe las compilaciones (evita ver varias "Keyglow" con ⌘Espacio).
touch build/.metadata_never_index
# Firma: un certificado estable hace que macOS recuerde el permiso de
# Monitorización de entrada entre compilaciones. Con firma ad hoc se pierde cada vez.
IDENTITY="${KEYGLOW_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -nE 's/.*[0-9A-F]{40} "(Apple Development: [^"]+)".*/\1/p' | head -1)}"
if [[ -n "$IDENTITY" ]]; then
    codesign --force --sign "$IDENTITY" "$APP" >/dev/null
    echo "✓ $APP (firmada con certificado de desarrollo)"
else
    codesign --force --sign - "$APP" >/dev/null
    echo "✓ $APP (firma ad hoc: macOS pedirá el permiso de nuevo en cada compilación)"
fi

#!/usr/bin/env bash
# Compila la versión de desarrollo: build/Keyglow Dev.app (aparece en Spotlight como "Keyglow Dev")
#   scripts/build-app.sh             # compila (en modo release)
#   scripts/build-app.sh --open      # compila y la abre
#
# Se llama "Keyglow Dev" y usa otro identificador para no mezclarse con la versión
# instalada: macOS guarda el permiso de Monitorización de entrada por app.
set -euo pipefail
cd "$(dirname "$0")/.."

OPEN=0
[[ "${1:-}" == "--open" ]] && OPEN=1
CONFIG=release
swift build -c "$CONFIG" --product Keyglow
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/Keyglow Dev.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Keyglow" "$APP/Contents/MacOS/Keyglow"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Themes "$APP/Contents/Resources/Themes"

PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.keyglow.dev" \
    -c "Set :CFBundleName Keyglow Dev" -c "Set :CFBundleDisplayName Keyglow Dev" "$PLIST"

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

if [[ $OPEN == 1 ]]; then
    osascript -e 'quit app id "io.github.keyglow.dev"' 2>/dev/null || true
    sleep 0.5
    open "$APP"
fi

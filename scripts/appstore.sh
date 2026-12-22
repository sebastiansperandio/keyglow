#!/usr/bin/env bash
# Arma la versión de Keyglow para la Mac App Store: universal y con sandbox.
#
#   scripts/appstore.sh            # arma build/appstore.noindex/Keyglow.xcarchive
#   scripts/appstore.sh --export   # además genera el .pkg firmado para la tienda
#   scripts/appstore.sh --upload   # además lo sube a App Store Connect (no lo envía a revisión)
#
# Requisitos: Xcode con la cuenta de desarrollador iniciada. Xcode gestiona los
# certificados de distribución y el perfil.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${KEYGLOW_STORE_VERSION:-1.0}"
BUILD="${KEYGLOW_STORE_BUILD:-2}"
TEAM="${KEYGLOW_TEAM:-U774FF5U82}"
IDENTITY=$(security find-identity -v -p codesigning | sed -nE 's/.*"(Apple Development: [^"]+)".*/\1/p' | head -1)
[[ -n "$IDENTITY" ]] || { echo "✗ No hay un certificado 'Apple Development' en el llavero."; exit 1; }

echo "→ Compilando Keyglow $VERSION ($BUILD) para la App Store…"
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}" --product Keyglow
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Keyglow"

OUT="build/appstore.noindex"
ARCHIVE="$OUT/Keyglow.xcarchive"
APP="$ARCHIVE/Products/Applications/Keyglow.app"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Themes"
cp "$BIN" "$APP/Contents/MacOS/Keyglow"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Themes/*.json "$APP/Contents/Resources/Themes/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

PLIST="$APP/Contents/Info.plist"
SDK=$(xcrun --sdk macosx --show-sdk-version)
SDK_BUILD=$(xcrun --sdk macosx --show-sdk-build-version)
XCODE_BUILD=$(xcodebuild -version | awk '/Build version/{print $3}')
XCODE_VERSION=$(xcodebuild -version | awk '/^Xcode/{split($2,v,"."); printf "%02d%d%d", v[1], v[2], v[3]}')
set_key() { plutil -replace "$1" "$2" "$3" "$PLIST"; }
set_key CFBundleShortVersionString -string "$VERSION"
set_key CFBundleVersion -string "$BUILD"
set_key NSHumanReadableCopyright -string "© 2026 Sebastian Sperandio"
set_key ITSAppUsesNonExemptEncryption -bool NO
set_key CFBundleSupportedPlatforms -json '["MacOSX"]'
set_key CFBundleInfoDictionaryVersion -string 6.0
set_key BuildMachineOSBuild -string "$(sw_vers -buildVersion)"
set_key DTPlatformName -string macosx
set_key DTPlatformVersion -string "$SDK"
set_key DTPlatformBuild -string "$SDK_BUILD"
set_key DTSDKName -string "macosx$SDK"
set_key DTSDKBuild -string "$SDK_BUILD"
set_key DTXcode -string "$XCODE_VERSION"
set_key DTXcodeBuild -string "$XCODE_BUILD"
set_key DTCompiler -string com.apple.compilers.llvm.clang.1_0

codesign --force --options runtime --sign "$IDENTITY" --entitlements Resources/AppStore.entitlements "$APP"
codesign --verify --strict "$APP"

cat > "$ARCHIVE/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>ApplicationProperties</key><dict>
<key>ApplicationPath</key><string>Applications/Keyglow.app</string>
<key>Architectures</key><array><string>arm64</string><string>x86_64</string></array>
<key>CFBundleIdentifier</key><string>io.github.keyglow</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>SigningIdentity</key><string>$IDENTITY</string>
<key>Team</key><string>$TEAM</string>
</dict>
<key>ArchiveVersion</key><integer>2</integer>
<key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
<key>Name</key><string>Keyglow</string>
<key>SchemeName</key><string>Keyglow</string>
</dict></plist>
PL
echo "✓ $ARCHIVE ($(ls "$APP/Contents/Resources/Themes" | wc -l | tr -d ' ') temas, $(lipo -archs "$APP/Contents/MacOS/Keyglow"))"

case "${1:-}" in
    --export) DEST=export ;;
    --upload) DEST=upload ;;
    *) exit 0 ;;
esac
cat > "$OUT/ExportOptions.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$DEST</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PL
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/ExportOptions.plist" \
    -exportPath "$OUT/export" -allowProvisioningUpdates

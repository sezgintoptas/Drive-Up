#!/bin/bash
set -euo pipefail

APP_PATH="${1:-build/DriveUp.xcarchive/Products/Applications/Drive Up.app}"
OUTPUT_DIR="${2:-payload}"

if [ ! -d "$APP_PATH" ]; then
  echo "Hata: Uygulama bulunamadi: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIR"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")
IDENTIFIER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP_PATH/Contents/Info.plist")

WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT

PKG_ROOT="$WORK_DIR/root"
SCRIPTS_DIR="$WORK_DIR/scripts"
COMPONENT_PLIST="$WORK_DIR/component.plist"
COMPONENT_PKG="$WORK_DIR/DriveUp-component.pkg"
FINAL_PKG="$OUTPUT_DIR/DriveUp-Installer.pkg"

mkdir -p "$PKG_ROOT/Applications" "$SCRIPTS_DIR"
ditto "$APP_PATH" "$PKG_ROOT/Applications/Drive Up.app"

# Prevent macOS Installer from relocating the bundle to an existing copy elsewhere on disk.
pkgbuild --analyze --root "$PKG_ROOT" "$COMPONENT_PLIST"
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$COMPONENT_PLIST"

cat > "$SCRIPTS_DIR/preinstall" <<'EOF'
#!/bin/bash
set -euo pipefail
# Gracefully close any running instance before replacing the app bundle.
if pgrep -x "Drive Up" >/dev/null 2>&1; then
  pkill -x "Drive Up" || true
  sleep 1
fi
exit 0
EOF
chmod +x "$SCRIPTS_DIR/preinstall"

cat > "$SCRIPTS_DIR/postinstall" <<'EOF'
#!/bin/bash
set -euo pipefail
# Remove quarantine attribute placed on downloaded unsigned bundles so future launches work smoothly.
if [ -d "/Applications/Drive Up.app" ]; then
  xattr -dr com.apple.quarantine "/Applications/Drive Up.app" 2>/dev/null || true
fi
exit 0
EOF
chmod +x "$SCRIPTS_DIR/postinstall"

pkgbuild \
  --root "$PKG_ROOT" \
  --component-plist "$COMPONENT_PLIST" \
  --scripts "$SCRIPTS_DIR" \
  --identifier "${IDENTIFIER}.pkg" \
  --version "$VERSION" \
  --install-location "/" \
  "$COMPONENT_PKG"

cat > "$WORK_DIR/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Drive Up</title>
  <options customize="never" require-scripts="false" rootVolumeOnly="true"/>
  <volume-check>
    <allowed-os-versions>
      <os-version min="14.0"/>
    </allowed-os-versions>
  </volume-check>
  <choices-outline>
    <line choice="default">
      <line choice="${IDENTIFIER}.pkg"/>
    </line>
  </choices-outline>
  <choice id="default"/>
  <choice id="${IDENTIFIER}.pkg" visible="false">
    <pkg-ref id="${IDENTIFIER}.pkg"/>
  </choice>
  <pkg-ref id="${IDENTIFIER}.pkg" version="${VERSION}" onConclusion="none">DriveUp-component.pkg</pkg-ref>
</installer-gui-script>
EOF

productbuild \
  --distribution "$WORK_DIR/distribution.xml" \
  --package-path "$WORK_DIR" \
  "$FINAL_PKG"

echo "Kurulum paketi hazir: $FINAL_PKG"

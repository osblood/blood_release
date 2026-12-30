#!/usr/bin/env bash
# Package Minimal Local Hero in Blood as a macOS arm64 .app bundle (.zip and .tar.gz).
# Use --check on Linux or macOS to validate scripts, bundle layout, and Info.plist XML without Darwin binaries.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.4}"
APP_NAME="Hero Blood Minimal.app"
BUNDLE_ID="tf.ourworld.hero.blood.minimal"
BIN_DIR="${HERO_BIN:-${PATH_BIN:-$HOME/hero/bin}}"
UI_HOME="${BLOOD_UI_HOME:-$HOME/.local/blood-ui}"
WGPU_DYLIB="${WGPU_DYLIB:-$UI_HOME/wgpu/lib/libwgpu_native.dylib}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
STAGE_MAC="${STAGE_MAC:-$ROOT_DIR/target/stage-macos}"
CHECK_DIR="$ROOT_DIR/target/check-macos-app"
ZIP_FILE="$DIST_DIR/Hero-Blood-Minimal-${VERSION}-macos-arm64.zip"
TAR_FILE="$DIST_DIR/Hero-Blood-Minimal-${VERSION}-macos-arm64.tar.gz"

BINS=(
  hnav
  hoffice
  hfoundry
  hfoundry_ui
  hplanner
  hplanner_ui
  hcommunicator
  hchat
  hlab
  hlab_ui
)

write_info_plist() {
  local dest="$1"
  cat > "$dest" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>Hero Blood Minimal</string>
  <key>CFBundleExecutable</key>
  <string>hero-blood-launch</string>
  <key>CFBundleIconFile</key>
  <string>hero-blood-navigator</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Hero Blood Minimal</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>LSArchitecturePriority</key>
  <array>
    <string>arm64</string>
  </array>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright 2026 Incubaid NV (Apache-2.0)</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>HeroBloodArchitectureNote</key>
  <string>Apple Silicon (arm64) only</string>
  <key>HeroBloodIconNote</key>
  <string>Bundled hero-blood-navigator.svg and 512x512 hero-blood-navigator.png in Contents/Resources/</string>
</dict>
</plist>
EOF
}

stage_common_bundle() {
  local app_dir="$1"
  mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Frameworks" "$app_dir/Contents/Resources"
  write_info_plist "$app_dir/Contents/Info.plist"
  install -m 0755 "$ROOT_DIR/scripts/hero-blood-launch" "$app_dir/Contents/MacOS/hero-blood-launch"
  install -m 0644 "$ROOT_DIR/LICENSE" "$app_dir/Contents/Resources/LICENSE"
  install -m 0644 "$ROOT_DIR/NOTICE" "$app_dir/Contents/Resources/NOTICE"
  install -m 0644 "$ROOT_DIR/README.md" "$app_dir/Contents/Resources/README.md"
  install -m 0644 "$ROOT_DIR/openrouter.env.example" "$app_dir/Contents/Resources/openrouter.env.example"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.svg" "$app_dir/Contents/Resources/hero-blood-navigator.svg"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.png" "$app_dir/Contents/Resources/hero-blood-navigator.png"
}

validate_plist() {
  local plist_path="$1"
  python3 - "$plist_path" "$BUNDLE_ID" "$VERSION" <<'PY'
import plistlib, sys
plist_path, bundle_id, version = sys.argv[1:4]
with open(plist_path, "rb") as f:
    data = plistlib.load(f)
assert data["CFBundleIdentifier"] == bundle_id, data
assert data["CFBundleExecutable"] == "hero-blood-launch", data
assert data["CFBundleIconFile"] == "hero-blood-navigator", data
assert data["LSMinimumSystemVersion"] == "13.0", data
assert data["NSHighResolutionCapable"] is True, data
assert data["CFBundleShortVersionString"] == version, data
assert data["LSArchitecturePriority"] == ["arm64"], data
print("   Info.plist XML valid:", plist_path)
PY
}

if [ "${1:-}" = "--check" ]; then
  echo "==> Checking macOS packager scripts and Info.plist XML"
  bash -n "$ROOT_DIR/scripts/package_macos.sh"
  bash -n "$ROOT_DIR/scripts/hero-blood-launch"
  bash -n "$ROOT_DIR/scripts/run.sh"
  rm -rf "$CHECK_DIR"
  trap 'rm -rf "$CHECK_DIR"' EXIT
  stage_common_bundle "$CHECK_DIR/$APP_NAME"
  validate_plist "$CHECK_DIR/$APP_NAME/Contents/Info.plist"
  test -x "$CHECK_DIR/$APP_NAME/Contents/MacOS/hero-blood-launch"
  for res in LICENSE NOTICE README.md openrouter.env.example hero-blood-navigator.svg hero-blood-navigator.png; do
    test -f "$CHECK_DIR/$APP_NAME/Contents/Resources/$res"
  done
  echo "PASS: macOS packager syntax, bundle skeleton, and Info.plist XML verified"
  exit 0
fi

HOST_OS="$(uname -s)"
HOST_ARCH="$(uname -m)"
if [ "$HOST_OS" != "Darwin" ]; then
  echo "ERROR: make package-macos requires macOS (Darwin arm64); current host is $HOST_OS/$HOST_ARCH." >&2
  echo "Run 'make check-macos-packager' on Linux to validate the packager and Info.plist, or run 'scripts/install.sh && make package-macos' on an Apple Silicon Mac." >&2
  exit 1
fi
if [ "$HOST_ARCH" != "arm64" ]; then
  echo "ERROR: Hero Blood Minimal macOS package supports Apple Silicon (arm64) only; found $HOST_ARCH." >&2
  exit 1
fi

rm -rf "$STAGE_MAC"
trap 'rm -rf "$STAGE_MAC"' EXIT
mkdir -p "$DIST_DIR"
APP_DIR="$STAGE_MAC/$APP_NAME"
stage_common_bundle "$APP_DIR"
validate_plist "$APP_DIR/Contents/Info.plist"

for b in "${BINS[@]}"; do
  src="$BIN_DIR/$b"
  test -x "$src" || { echo "ERROR: missing binary $src (run bash scripts/install.sh first)" >&2; exit 1; }
  if command -v file >/dev/null 2>&1; then
    desc="$(file "$src")"
    if ! grep -q "Mach-O" <<<"$desc" || ! grep -q "arm64" <<<"$desc"; then
      echo "ERROR: $src is not an arm64 Mach-O binary: $desc" >&2
      exit 1
    fi
  fi
  install -m 0755 "$src" "$APP_DIR/Contents/MacOS/$b"
  if command -v install_name_tool >/dev/null 2>&1; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_DIR/Contents/MacOS/$b" 2>/dev/null || true
  fi
done

test -f "$WGPU_DYLIB" || { echo "ERROR: missing $WGPU_DYLIB" >&2; exit 1; }
install -m 0644 "$WGPU_DYLIB" "$APP_DIR/Contents/Frameworks/libwgpu_native.dylib"

rm -f "$ZIP_FILE" "$TAR_FILE"
if command -v ditto >/dev/null 2>&1; then
  ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_FILE"
else
  (cd "$STAGE_MAC" && zip -ry "$ZIP_FILE" "$APP_NAME")
fi
tar -C "$STAGE_MAC" -czf "$TAR_FILE" "$APP_NAME"

ls -lh "$ZIP_FILE" "$TAR_FILE"

#!/usr/bin/env bash
# Package Local Hero in Blood (Standard & Lite) as macOS arm64 .app bundles (.zip and .tar.gz).
# Use --check on Linux or macOS to validate scripts, Standard+Lite bundle layout, and Info.plist XML.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.6}"
VARIANT="${VARIANT:-all}"
BIN_DIR="${HERO_BIN:-${PATH_BIN:-$HOME/hero/bin}}"
VOICE_DIR="${HERO_VOICE_MODELS_DIR:-${PATH_VAR:-$HOME/hero/var}/voice}"
UI_HOME="${BLOOD_UI_HOME:-$HOME/.local/blood-ui}"
WGPU_DYLIB="${WGPU_DYLIB:-$UI_HOME/wgpu/lib/libwgpu_native.dylib}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
STAGE_MAC="${STAGE_MAC:-$ROOT_DIR/target/stage-macos}"
CHECK_DIR="$ROOT_DIR/target/check-macos-app"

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
  hproc
  hvoice
  htts
)

VOICE_STT_FILES=(
  en-es-it-pt.tzf.gz
  silero_vad.onnx.gz
  tinylid.bin.gz
  tinypar.tpar.gz
)

VOICE_TTS_FILES=(
  config.json
  tokenizer.json
  default-voice.safetensors
  model.q8.gguf
)

variant_meta() {
  local v="$1"
  if [ "$v" = "standard" ]; then
    APP_NAME="Hero Blood.app"
    BUNDLE_NAME="Hero Blood"
    BUNDLE_ID="tf.ourworld.hero.blood"
    ARCHIVE_BASE="Hero-Blood-${VERSION}-macos-arm64"
  elif [ "$v" = "lite" ]; then
    APP_NAME="Hero Blood Lite.app"
    BUNDLE_NAME="Hero Blood Lite"
    BUNDLE_ID="tf.ourworld.hero.blood.lite"
    ARCHIVE_BASE="Hero-Blood-Lite-${VERSION}-macos-arm64"
  else
    echo "ERROR: unknown macOS variant '$v' (expected standard, lite, or all)" >&2
    exit 1
  fi
}

write_info_plist() {
  local dest="$1"
  local display_name="$2"
  local bundle_id="$3"
  cat > "$dest" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>${display_name}</string>
  <key>CFBundleExecutable</key>
  <string>hero-blood-launch</string>
  <key>CFBundleIconFile</key>
  <string>hero-blood-navigator</string>
  <key>CFBundleIdentifier</key>
  <string>${bundle_id}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${display_name}</string>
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
  local display_name="$2"
  local bundle_id="$3"
  mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Frameworks" "$app_dir/Contents/Resources"
  write_info_plist "$app_dir/Contents/Info.plist" "$display_name" "$bundle_id"
  install -m 0755 "$ROOT_DIR/scripts/hero-blood-launch" "$app_dir/Contents/MacOS/hero-blood-launch"
  ln -sf "hero-blood-launch" "$app_dir/Contents/MacOS/heroblood"
  ln -sf "hero-blood-launch" "$app_dir/Contents/MacOS/bloodos"
  install -m 0644 "$ROOT_DIR/LICENSE" "$app_dir/Contents/Resources/LICENSE"
  install -m 0644 "$ROOT_DIR/NOTICE" "$app_dir/Contents/Resources/NOTICE"
  install -m 0644 "$ROOT_DIR/README.md" "$app_dir/Contents/Resources/README.md"
  install -m 0644 "$ROOT_DIR/openrouter.env.example" "$app_dir/Contents/Resources/openrouter.env.example"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.svg" "$app_dir/Contents/Resources/hero-blood-navigator.svg"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.png" "$app_dir/Contents/Resources/hero-blood-navigator.png"
}

stage_voice_models() {
  local app_dir="$1"
  mkdir -p "$app_dir/Contents/Resources/voice/phonon-31m-en"
  for f in "${VOICE_STT_FILES[@]}"; do
    test -s "$VOICE_DIR/$f" || { echo "ERROR: missing STT model $VOICE_DIR/$f" >&2; exit 1; }
    install -m 0644 "$VOICE_DIR/$f" "$app_dir/Contents/Resources/voice/$f"
  done
  for f in "${VOICE_TTS_FILES[@]}"; do
    test -s "$VOICE_DIR/phonon-31m-en/$f" || { echo "ERROR: missing TTS model $VOICE_DIR/phonon-31m-en/$f" >&2; exit 1; }
    install -m 0644 "$VOICE_DIR/phonon-31m-en/$f" "$app_dir/Contents/Resources/voice/phonon-31m-en/$f"
  done
}

validate_plist() {
  local plist_path="$1"
  local bundle_id="$2"
  local display_name="$3"
  python3 - "$plist_path" "$bundle_id" "$display_name" "$VERSION" <<'PY'
import plistlib, sys
plist_path, bundle_id, display_name, version = sys.argv[1:5]
with open(plist_path, "rb") as f:
    data = plistlib.load(f)
assert data["CFBundleIdentifier"] == bundle_id, data
assert data["CFBundleDisplayName"] == display_name, data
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
  echo "==> Checking macOS packager scripts and Standard + Lite Info.plist XML"
  bash -n "$ROOT_DIR/scripts/package_macos.sh"
  bash -n "$ROOT_DIR/scripts/hero-blood-launch"
  bash -n "$ROOT_DIR/scripts/run.sh"
  bash -n "$ROOT_DIR/scripts/test_e2e.sh"
  rm -rf "$CHECK_DIR"
  trap 'rm -rf "$CHECK_DIR"' EXIT
  for v in standard lite; do
    variant_meta "$v"
    stage_common_bundle "$CHECK_DIR/$v/$APP_NAME" "$BUNDLE_NAME" "$BUNDLE_ID"
    validate_plist "$CHECK_DIR/$v/$APP_NAME/Contents/Info.plist" "$BUNDLE_ID" "$BUNDLE_NAME"
    test -x "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/hero-blood-launch"
    test -L "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/heroblood"
    test -L "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/bloodos"
    for res in LICENSE NOTICE README.md openrouter.env.example hero-blood-navigator.svg hero-blood-navigator.png; do
      test -f "$CHECK_DIR/$v/$APP_NAME/Contents/Resources/$res"
    done
  done
  echo "PASS: macOS packager syntax, Standard+Lite bundle skeletons, and Info.plist XML verified"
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
  echo "ERROR: Hero Blood macOS package supports Apple Silicon (arm64) only; found $HOST_ARCH." >&2
  exit 1
fi

if [ "$VARIANT" = "all" ]; then
  VARIANTS=(standard lite)
else
  VARIANTS=("$VARIANT")
fi

rm -rf "$STAGE_MAC"
trap 'rm -rf "$STAGE_MAC"' EXIT
mkdir -p "$DIST_DIR"

for v in "${VARIANTS[@]}"; do
  variant_meta "$v"
  V_STAGE="$STAGE_MAC/$v"
  APP_DIR="$V_STAGE/$APP_NAME"
  stage_common_bundle "$APP_DIR" "$BUNDLE_NAME" "$BUNDLE_ID"
  validate_plist "$APP_DIR/Contents/Info.plist" "$BUNDLE_ID" "$BUNDLE_NAME"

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

  if [ "$v" = "standard" ]; then
    stage_voice_models "$APP_DIR"
  fi

  ZIP_FILE="$DIST_DIR/${ARCHIVE_BASE}.zip"
  TAR_FILE="$DIST_DIR/${ARCHIVE_BASE}.tar.gz"
  rm -f "$ZIP_FILE" "$TAR_FILE"
  if command -v ditto >/dev/null 2>&1; then
    ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_FILE"
  else
    (cd "$V_STAGE" && zip -ry "$ZIP_FILE" "$APP_NAME")
  fi
  tar -C "$V_STAGE" -czf "$TAR_FILE" "$APP_NAME"
  ls -lh "$ZIP_FILE" "$TAR_FILE"
done

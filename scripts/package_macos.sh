#!/usr/bin/env bash
# Package Local Hero in Blood (Standard & Lite) as macOS arm64 .app bundles (.dmg, .zip, and .tar.gz).
# Use --check on Linux or macOS to validate scripts, Standard+Lite bundle layout, DMG staging, and Info.plist XML.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.19}"
VARIANT="${VARIANT:-all}"
ALLOW_CROSS_MACOS="${ALLOW_CROSS_MACOS:-0}"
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
  hbiz
  hfoundry
  hplanner
  hcommunicator
  hchat
  hmail
  hcal
  hcontacts
  hmeet
  hlab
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
    VOL_NAME="Hero Blood ${VERSION}"
    ARCHIVE_BASE="Hero-Blood-${VERSION}-macos-arm64"
  elif [ "$v" = "lite" ]; then
    APP_NAME="Hero Blood Lite.app"
    BUNDLE_NAME="Hero Blood Lite"
    BUNDLE_ID="tf.ourworld.hero.blood.lite"
    VOL_NAME="Hero Blood Lite ${VERSION}"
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
  printf '%s\n' "$VERSION" > "$app_dir/Contents/Resources/VERSION"
  install -m 0644 "$ROOT_DIR/openrouter.env.example" "$app_dir/Contents/Resources/openrouter.env.example"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.svg" "$app_dir/Contents/Resources/hero-blood-navigator.svg"
  install -m 0644 "$ROOT_DIR/assets/hero-blood-navigator.png" "$app_dir/Contents/Resources/hero-blood-navigator.png"
  if [ "${SKIP_BOOKS:-0}" != "1" ]; then
    bash "$ROOT_DIR/scripts/collect_books.sh" "$app_dir/Contents/Resources/books"
  fi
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

stage_dmg_layout() {
  local app_dir="$1"
  local dmg_stage="$2"
  local app_name="$3"
  rm -rf "$dmg_stage"
  mkdir -p "$dmg_stage"
  if command -v ditto >/dev/null 2>&1; then
    ditto "$app_dir" "$dmg_stage/$app_name"
  else
    cp -a "$app_dir" "$dmg_stage/$app_name"
  fi
  ln -s /Applications "$dmg_stage/Applications"
}

sign_app_bundle() {
  local app_dir="$1"
  if [ -n "${APPLE_SIGN_IDENTITY:-}" ]; then
    echo "==> Code signing $app_dir with Developer ID ($APPLE_SIGN_IDENTITY)"
    local f
    if [ -d "$app_dir/Contents/Frameworks" ]; then
      for f in "$app_dir/Contents/Frameworks"/*.dylib; do
        [ -f "$f" ] || continue
        codesign --force --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$f"
      done
    fi
    for f in "$app_dir/Contents/MacOS"/*; do
      [ -f "$f" ] && [ ! -L "$f" ] || continue
      codesign --force --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$f"
    done
    codesign --force --deep --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$app_dir"
    codesign --verify --deep --strict "$app_dir"
  elif command -v codesign >/dev/null 2>&1; then
    echo "==> Ad-hoc signing $app_dir (APPLE_SIGN_IDENTITY not set)"
    codesign --force --deep --sign - "$app_dir" || true
  fi
}

notarize_and_staple() {
  local dmg_file="$1"
  local app_dir="$2"
  [ -n "${APPLE_SIGN_IDENTITY:-}" ] || return 0
  local notary_args=()
  if [ -n "${APPLE_NOTARY_PROFILE:-}" ]; then
    notary_args=(--keychain-profile "$APPLE_NOTARY_PROFILE")
  elif [ -n "${APPLE_NOTARY_KEY_PATH:-}" ] && [ -n "${APPLE_NOTARY_KEY_ID:-}" ] && [ -n "${APPLE_NOTARY_ISSUER:-}" ]; then
    notary_args=(--key "$APPLE_NOTARY_KEY_PATH" --key-id "$APPLE_NOTARY_KEY_ID" --issuer "$APPLE_NOTARY_ISSUER")
  elif [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ] && [ -n "${APPLE_APP_PASSWORD:-}" ]; then
    notary_args=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD")
  else
    echo "==> Skipping notarization (no APPLE_NOTARY_PROFILE or notary credentials set)"
    return 0
  fi

  echo "==> Submitting $(basename "$dmg_file") for Apple notarization"
  xcrun notarytool submit "$dmg_file" "${notary_args[@]}" --wait
  echo "==> Stapling notarization ticket to $(basename "$dmg_file") and $(basename "$app_dir")"
  xcrun stapler staple "$dmg_file"
  xcrun stapler staple "$app_dir" || true
}

if [ "${1:-}" = "--check" ]; then
  echo "==> Checking macOS packager scripts, DMG layout, and Standard + Lite Info.plist XML"
  bash -n "$ROOT_DIR/scripts/package_macos.sh"
  bash -n "$ROOT_DIR/scripts/collect_books.sh"
  bash -n "$ROOT_DIR/scripts/hero-blood-launch"
  bash -n "$ROOT_DIR/scripts/run.sh"
  bash -n "$ROOT_DIR/scripts/test_e2e.sh"
  sh -n "$ROOT_DIR/get.sh"
  rm -rf "$CHECK_DIR"
  trap 'rm -rf "$CHECK_DIR"' EXIT
  for v in standard lite; do
    variant_meta "$v"
    SKIP_BOOKS=1 stage_common_bundle "$CHECK_DIR/$v/$APP_NAME" "$BUNDLE_NAME" "$BUNDLE_ID"
    validate_plist "$CHECK_DIR/$v/$APP_NAME/Contents/Info.plist" "$BUNDLE_ID" "$BUNDLE_NAME"
    test -x "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/hero-blood-launch"
    test -L "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/heroblood"
    test -L "$CHECK_DIR/$v/$APP_NAME/Contents/MacOS/bloodos"
    for res in LICENSE NOTICE README.md openrouter.env.example hero-blood-navigator.svg hero-blood-navigator.png; do
      test -f "$CHECK_DIR/$v/$APP_NAME/Contents/Resources/$res"
    done
    stage_dmg_layout "$CHECK_DIR/$v/$APP_NAME" "$CHECK_DIR/dmg-$v" "$APP_NAME"
    test -d "$CHECK_DIR/dmg-$v/$APP_NAME/Contents"
    test -L "$CHECK_DIR/dmg-$v/Applications"
    test "$(readlink "$CHECK_DIR/dmg-$v/Applications")" = "/Applications"
  done
  echo "PASS: macOS packager syntax, Standard+Lite bundle + DMG skeletons, and Info.plist XML verified"
  exit 0
fi

if [ "${1:-}" = "--cross" ]; then
  ALLOW_CROSS_MACOS=1
  shift
fi

HOST_OS="$(uname -s)"
HOST_ARCH="$(uname -m)"
CROSS_MODE=0
if [ "$HOST_OS" != "Darwin" ]; then
  if [ "$ALLOW_CROSS_MACOS" = "1" ]; then
    CROSS_MODE=1
  else
    echo "ERROR: make package-macos requires macOS (Darwin arm64); current host is $HOST_OS/$HOST_ARCH." >&2
    echo "Run 'make check-macos-packager' on Linux to validate the packager and Info.plist, pass --cross / ALLOW_CROSS_MACOS=1 with arm64 farm binaries, or run 'scripts/install.sh && make package-macos' on an Apple Silicon Mac." >&2
    exit 1
  fi
elif [ "$HOST_ARCH" != "arm64" ]; then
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

  if [ -f "$WGPU_DYLIB" ]; then
    install -m 0644 "$WGPU_DYLIB" "$APP_DIR/Contents/Frameworks/libwgpu_native.dylib"
  fi

  if [ "$v" = "standard" ]; then
    stage_voice_models "$APP_DIR"
  fi

  if [ "$CROSS_MODE" = "0" ]; then
    sign_app_bundle "$APP_DIR"
  fi

  DMG_STAGE="$STAGE_MAC/dmg-$v"
  DMG_FILE="$DIST_DIR/${ARCHIVE_BASE}.dmg"
  ZIP_FILE="$DIST_DIR/${ARCHIVE_BASE}.zip"
  TAR_FILE="$DIST_DIR/${ARCHIVE_BASE}.tar.gz"
  rm -f "$DMG_FILE" "$ZIP_FILE" "$TAR_FILE"

  if [ "$CROSS_MODE" = "0" ]; then
    stage_dmg_layout "$APP_DIR" "$DMG_STAGE" "$APP_NAME"
    hdiutil create -volname "$VOL_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_FILE"
    if [ -n "${APPLE_SIGN_IDENTITY:-}" ]; then
      codesign --force --timestamp --sign "$APPLE_SIGN_IDENTITY" "$DMG_FILE"
    fi
    notarize_and_staple "$DMG_FILE" "$APP_DIR"
  fi

  if command -v ditto >/dev/null 2>&1; then
    ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_FILE"
  else
    (cd "$V_STAGE" && zip -ry "$ZIP_FILE" "$APP_NAME")
  fi
  tar -C "$V_STAGE" -czf "$TAR_FILE" "$APP_NAME"
  if [ "$CROSS_MODE" = "0" ]; then
    ls -lh "$DMG_FILE" "$ZIP_FILE" "$TAR_FILE"
  else
    ls -lh "$ZIP_FILE" "$TAR_FILE"
  fi
done

SUM_FILE="$DIST_DIR/SHA256SUMS-macos-arm64.txt"
(
  cd "$DIST_DIR"
  MAC_FILES=()
  for f in \
    "Hero-Blood-${VERSION}-macos-arm64.dmg" \
    "Hero-Blood-${VERSION}-macos-arm64.zip" \
    "Hero-Blood-${VERSION}-macos-arm64.tar.gz" \
    "Hero-Blood-Lite-${VERSION}-macos-arm64.dmg" \
    "Hero-Blood-Lite-${VERSION}-macos-arm64.zip" \
    "Hero-Blood-Lite-${VERSION}-macos-arm64.tar.gz"; do
    [ -f "$f" ] && MAC_FILES+=("$f")
  done
  if [ "${#MAC_FILES[@]}" -gt 0 ]; then
    if command -v shasum >/dev/null 2>&1; then
      shasum -a 256 "${MAC_FILES[@]}" > "$SUM_FILE"
    else
      sha256sum "${MAC_FILES[@]}" > "$SUM_FILE"
    fi
  fi
)
if [ -f "$SUM_FILE" ]; then
  echo "==> macOS arm64 checksums ($SUM_FILE):"
  cat "$SUM_FILE"
fi

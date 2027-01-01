#!/bin/sh
# 1-line binary installer for Local Hero in Blood (Apache-2.0).
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/osblood/blood_release/development/get.sh | sh
# Options (env vars):
#   BLOOD_VARIANT=standard|lite     Default: standard
#   BLOOD_VERSION=latest|v0.1.19    Default: latest
#   BLOOD_PORTABLE=0|1              Force portable tarball install in ~/.local/opt/hero-blood (Linux)
#   BLOOD_BASE_URL=<url>            Override download base URL (e.g. local test server or mirror)
#   BLOOD_CLEAR_QUARANTINE=0|1      macOS: clear com.apple.quarantine after install (default: 0)
set -eu

REPO="${BLOOD_GITHUB_REPO:-osblood/blood_release}"
VARIANT="${BLOOD_VARIANT:-standard}"
VERSION_REQ="${BLOOD_VERSION:-latest}"
PORTABLE="${BLOOD_PORTABLE:-0}"
BASE_URL_OVERRIDE="${BLOOD_BASE_URL:-}"
CLEAR_QUARANTINE="${BLOOD_CLEAR_QUARANTINE:-0}"

case "$VARIANT" in
  standard|lite) ;;
  *)
    printf 'ERROR: unsupported BLOOD_VARIANT=%s (expected standard or lite)\n' "$VARIANT" >&2
    exit 1
    ;;
esac

OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS/$ARCH" in
  Linux/x86_64|Linux/amd64)
    PLATFORM="linux-x86_64"
    ;;
  Darwin/arm64)
    PLATFORM="macos-arm64"
    ;;
  *)
    printf 'ERROR: unsupported OS/architecture: %s/%s (supported: Linux x86_64, macOS arm64)\n' "$OS" "$ARCH" >&2
    exit 1
    ;;
esac

for need in curl tar awk; do
  if ! command -v "$need" >/dev/null 2>&1; then
    printf 'ERROR: required tool "%s" not found in PATH\n' "$need" >&2
    exit 1
  fi
done

CACHE_BASE="${TMPDIR:-${XDG_CACHE_HOME:-$HOME/.cache}/hero-blood-install}"
mkdir -p "$CACHE_BASE"
WORK_DIR="$CACHE_BASE/run.$$"
mkdir -p "$WORK_DIR"
cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT HUP INT TERM

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

fetch_file() {
  url="$1"
  out="$2"
  progress="${3:-0}"
  proto="=https"
  if [ -n "$BASE_URL_OVERRIDE" ]; then
    proto="=http,https"
  fi
  if [ "$progress" = "1" ] && [ -t 2 ]; then
    curl -fL --progress-bar --proto "$proto" --max-redirs 5 --connect-timeout 15 --max-time 600 -o "$out" "$url"
  else
    curl -fsSL --proto "$proto" --max-redirs 5 --connect-timeout 15 --max-time 600 -o "$out" "$url"
  fi
}

resolve_tag() {
  if [ "$VERSION_REQ" != "latest" ]; then
    case "$VERSION_REQ" in
      v*) printf '%s\n' "$VERSION_REQ" ;;
      *) printf 'v%s\n' "$VERSION_REQ" ;;
    esac
    return 0
  fi
  if [ -n "$BASE_URL_OVERRIDE" ]; then
    if fetch_file "${BASE_URL_OVERRIDE%/}/SHA256SUMS.txt" "$WORK_DIR/sums_probe.txt" 0 2>/dev/null; then
      ver="$(sed -n 's/.*hero-blood_\([0-9][0-9.]*\)_amd64\.deb.*/\1/p' "$WORK_DIR/sums_probe.txt" | head -n 1)"
      if [ -n "$ver" ]; then
        printf 'v%s\n' "$ver"
        return 0
      fi
    fi
    printf 'ERROR: set BLOOD_VERSION=v0.1.19 when using BLOOD_BASE_URL without GitHub API\n' >&2
    exit 1
  fi
  api_url="https://api.github.com/repos/${REPO}/releases/latest"
  tag="$(curl -fsSL --proto "=https" --connect-timeout 15 --max-time 30 "$api_url" \
    | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  if [ -z "$tag" ]; then
    printf 'ERROR: could not resolve latest release tag from %s\n' "$api_url" >&2
    exit 1
  fi
  printf '%s\n' "$tag"
}

printf '==> Checking latest Blood OS release...\n'
TAG="$(resolve_tag)"
VER="${TAG#v}"
if [ -n "$BASE_URL_OVERRIDE" ]; then
  BASE_URL="${BASE_URL_OVERRIDE%/}"
else
  BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
fi

if [ "$PLATFORM" = "linux-x86_64" ]; then
  SUM_NAME="SHA256SUMS.txt"
else
  SUM_NAME="SHA256SUMS-macos-arm64.txt"
fi

printf '==> Installing Blood OS %s (%s, %s)\n' "$TAG" "$VARIANT" "$PLATFORM"
fetch_file "${BASE_URL}/${SUM_NAME}" "$WORK_DIR/${SUM_NAME}" 0

verify_asset_sha256() {
  asset="$1"
  filepath="$2"
  expected="$(awk -v f="$asset" '$2 == f || $2 == ("*" f) { print $1; exit }' "$WORK_DIR/${SUM_NAME}")"
  if [ -z "$expected" ]; then
    printf 'ERROR: %s missing entry for %s\n' "$SUM_NAME" "$asset" >&2
    exit 1
  fi
  actual="$(sha256_of "$filepath")"
  if [ "$actual" != "$expected" ]; then
    printf 'ERROR: SHA256 mismatch for %s (expected %s, got %s)\n' "$asset" "$expected" "$actual" >&2
    exit 1
  fi
  printf '    SHA256 verified: %s\n' "$asset"
}

if [ "$PLATFORM" = "linux-x86_64" ]; then
  use_deb=0
  if [ "$PORTABLE" != "1" ] && command -v apt-get >/dev/null 2>&1; then
    if [ "$(id -u)" -eq 0 ] || (command -v sudo >/dev/null 2>&1 && (sudo -n true 2>/dev/null || [ -t 0 ])); then
      use_deb=1
    fi
  fi

  if [ "$use_deb" -eq 1 ]; then
    if [ "$VARIANT" = "standard" ]; then
      ASSET="hero-blood_${VER}_amd64.deb"
    else
      ASSET="hero-blood-lite_${VER}_amd64.deb"
    fi
    printf '==> Downloading %s...\n' "$ASSET"
    fetch_file "${BASE_URL}/${ASSET}" "$WORK_DIR/${ASSET}" 1
    printf '==> Verifying SHA256 checksum...\n'
    verify_asset_sha256 "$ASSET" "$WORK_DIR/${ASSET}"
    printf '==> Extracting & installing...\n'
    if [ "$(id -u)" -eq 0 ]; then
      apt-get update -qq || true
      apt-get install -y "$WORK_DIR/${ASSET}"
    else
      sudo apt-get update -qq || true
      sudo apt-get install -y "$WORK_DIR/${ASSET}"
    fi
    printf '==> Updating desktop launcher & icons...\n'
    if [ -f "$HOME/.local/share/applications/hero-blood-navigator.desktop" ]; then
      rm -f "$HOME/.local/share/applications/hero-blood-navigator.desktop"
      command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
    fi
  else
    if [ "$VARIANT" = "standard" ]; then
      ROOT_NAME="hero-blood-${VER}-linux-x86_64"
    else
      ROOT_NAME="hero-blood-lite-${VER}-linux-x86_64"
    fi
    ASSET="${ROOT_NAME}.tar.gz"
    printf '==> Downloading %s...\n' "$ASSET"
    fetch_file "${BASE_URL}/${ASSET}" "$WORK_DIR/${ASSET}" 1
    printf '==> Verifying SHA256 checksum...\n'
    verify_asset_sha256 "$ASSET" "$WORK_DIR/${ASSET}"
    printf '==> Extracting & installing...\n'

    OPT_DIR="$HOME/.local/opt/hero-blood"
    BIN_LINK_DIR="$HOME/.local/bin"
    APP_MENU_DIR="$HOME/.local/share/applications"
    ICON_DIR="$HOME/.local/share/icons/hicolor"
    mkdir -p "$HOME/.local/opt" "$BIN_LINK_DIR" "$APP_MENU_DIR" "$ICON_DIR"
    tar -xzf "$WORK_DIR/${ASSET}" -C "$WORK_DIR"
    rm -rf "$OPT_DIR"
    mv "$WORK_DIR/${ROOT_NAME}" "$OPT_DIR"
    printf '==> Updating desktop launcher & icons...\n'
    ln -sf "$OPT_DIR/hero-blood-launch" "$BIN_LINK_DIR/hero-blood-launch"
    ln -sf "$OPT_DIR/hero-blood-launch" "$BIN_LINK_DIR/heroblood"
    ln -sf "$OPT_DIR/hero-blood-launch" "$BIN_LINK_DIR/bloodos"
    if [ -d "$OPT_DIR/share/icons/hicolor" ]; then
      cp -R "$OPT_DIR/share/icons/hicolor/." "$ICON_DIR/" 2>/dev/null || true
      command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t "$ICON_DIR" >/dev/null 2>&1 || true
    fi
    if [ -d "$OPT_DIR/share/applications" ]; then
      for df in "$OPT_DIR/share/applications"/*.desktop; do
        [ -f "$df" ] || continue
        base="$(basename "$df")"
        sed "s|^Exec=hero-blood-launch$|Exec=$BIN_LINK_DIR/hero-blood-launch|; s|^Exec=\\([^/]\\)|Exec=$OPT_DIR/bin/\\1|" "$df" > "$APP_MENU_DIR/${base}.new"
        chmod 0644 "$APP_MENU_DIR/${base}.new"
        mv -f "$APP_MENU_DIR/${base}.new" "$APP_MENU_DIR/$base"
      done
    fi
    cat > "$APP_MENU_DIR/hero-blood-navigator.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Hero Blood Navigator
Comment=Local Hero in Blood with Offline Voice (STT + TTS)
Exec=$BIN_LINK_DIR/hero-blood-launch
Icon=hero-blood-navigator
Terminal=false
Categories=Utility;Office;Development;
StartupNotify=true
StartupWMClass=hnav
EOF
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APP_MENU_DIR" >/dev/null 2>&1 || true
    printf '    Installed portable Blood OS to %s\n' "$OPT_DIR"
    printf '    Updated desktop app menu entry: %s/hero-blood-navigator.desktop\n' "$APP_MENU_DIR"
    printf '    Linked %s/heroblood (ensure %s is in PATH)\n' "$BIN_LINK_DIR" "$BIN_LINK_DIR"
  fi
else
  if [ "$VARIANT" = "standard" ]; then
    APP_NAME="Hero Blood.app"
    ASSET="Hero-Blood-${VER}-macos-arm64.tar.gz"
  else
    APP_NAME="Hero Blood Lite.app"
    ASSET="Hero-Blood-Lite-${VER}-macos-arm64.tar.gz"
  fi
  printf '==> Downloading %s...\n' "$ASSET"
  fetch_file "${BASE_URL}/${ASSET}" "$WORK_DIR/${ASSET}" 1
  printf '==> Verifying SHA256 checksum...\n'
  verify_asset_sha256 "$ASSET" "$WORK_DIR/${ASSET}"
  printf '==> Extracting & installing...\n'

  if [ -w "/Applications" ]; then
    APP_PARENT="/Applications"
  else
    APP_PARENT="$HOME/Applications"
    mkdir -p "$APP_PARENT"
  fi
  tar -xzf "$WORK_DIR/${ASSET}" -C "$WORK_DIR"
  rm -rf "$APP_PARENT/$APP_NAME"
  mv "$WORK_DIR/$APP_NAME" "$APP_PARENT/$APP_NAME"

  printf '==> Updating desktop launcher & icons...\n'

  BIN_LINK_DIR="$HOME/.local/bin"
  mkdir -p "$BIN_LINK_DIR"
  ln -sf "$APP_PARENT/$APP_NAME/Contents/MacOS/hero-blood-launch" "$BIN_LINK_DIR/hero-blood-launch"
  ln -sf "$APP_PARENT/$APP_NAME/Contents/MacOS/hero-blood-launch" "$BIN_LINK_DIR/heroblood"
  ln -sf "$APP_PARENT/$APP_NAME/Contents/MacOS/hero-blood-launch" "$BIN_LINK_DIR/bloodos"

  if [ "$CLEAR_QUARANTINE" = "1" ] && command -v xattr >/dev/null 2>&1; then
    xattr -cr "$APP_PARENT/$APP_NAME" || true
  else
    printf '    macOS Gatekeeper note (one-time if unsigned): xattr -cr "%s/%s"\n' "$APP_PARENT" "$APP_NAME"
  fi
  printf '    Installed %s/%s\n' "$APP_PARENT" "$APP_NAME"
fi

printf '\nRun '\''heroblood'\'' to launch Blood Navigator and install additional apps from Marketplace (or '\''heroblood list-apps'\'' / '\''heroblood install photo music'\'').\n'

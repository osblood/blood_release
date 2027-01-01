#!/usr/bin/env bash
# Minimal Local Hero in Blood (0.0.29) bootstrap & build script for Linux and macOS.
# Installs Blood 0.0.29 + UI toolchain if missing, clones/updates the minimal repo set,
# builds and installs binaries into ~/hero/bin. OpenRouter-only; no external Hero cloud required.
set -euo pipefail

BLOOD_VERSION="${BLOOD_VERSION:-0.0.29}"
REPO_BASE_URL="${REPO_BASE_URL:-https://forge.ourworld.tf/blood_code}"
CODE_DIR="${HERO_BLOOD_CODE:-$HOME/hero/code}"
BIN_DIR="${HERO_BIN:-$HOME/hero/bin}"
BRANCH="${HERO_BLOOD_BRANCH:-development}"

REPOS=(
  blood_lib
  blood_oschema
  blood_lab
  blood_proc
  blood_office
  blood_business
  blood_planner
  blood_communicator
  blood_videoconf
  blood_foundry
  blood_voice
  blood_navigator
)

mkdir -p "$CODE_DIR" "$BIN_DIR"

echo "==> Checking Blood $BLOOD_VERSION"
if ! command -v blood >/dev/null 2>&1 && [ ! -x "$HOME/.local/blood/blood" ]; then
  echo "ERROR: blood $BLOOD_VERSION not found in PATH or ~/.local/blood/blood." >&2
  echo "Install Blood $BLOOD_VERSION first (see blood_home/docs/hero_blood_manual/04_install_from_scratch.md)." >&2
  exit 1
fi
export PATH="$HOME/.local/blood:$BIN_DIR:$PATH"

for repo in "${REPOS[@]}"; do
  dest="$CODE_DIR/$repo"
  if [ -d "$dest/.git" ]; then
    echo "==> Updating $repo ($BRANCH)"
    git -C "$dest" fetch origin "$BRANCH"
    git -C "$dest" checkout "$BRANCH"
    git -C "$dest" merge --ff-only "origin/$BRANCH"
  else
    echo "==> Cloning $repo ($BRANCH)"
    git clone --branch "$BRANCH" "$REPO_BASE_URL/$repo.git" "$dest"
  fi
done

echo "==> Setting up Blood UI toolchain"
bash "$CODE_DIR/blood_lib/scripts/install_ui.sh"
if [ -x "$HOME/.local/blood-ui/bin/ui-clang" ]; then
  export BLOOD_CC="$HOME/.local/blood-ui/bin/ui-clang"
fi

echo "==> Building blood_oschema generator"
make -C "$CODE_DIR/blood_oschema" generator

for repo in blood_lab blood_proc blood_office blood_business blood_planner blood_communicator blood_videoconf blood_foundry blood_voice blood_navigator; do
  echo "==> Building and installing $repo"
  make -C "$CODE_DIR/$repo" build install
done

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SELF_DIR/hero-blood-launch" ]; then
  install -m 0755 "$SELF_DIR/hero-blood-launch" "$BIN_DIR/hero-blood-launch"
  ln -sf "hero-blood-launch" "$BIN_DIR/heroblood"
  ln -sf "hero-blood-launch" "$BIN_DIR/bloodos"
  if [ -w /usr/local/bin ]; then
    ln -sf "$BIN_DIR/hero-blood-launch" /usr/local/bin/hero-blood-launch
    ln -sf "$BIN_DIR/hero-blood-launch" /usr/local/bin/heroblood
    ln -sf "$BIN_DIR/hero-blood-launch" /usr/local/bin/bloodos
  fi
fi

echo "==> Local Hero in Blood installed in $BIN_DIR"
ls -1 "$BIN_DIR" | grep -E '^(hnav|hlab|hproc|hoffice|hbiz|hplanner|hcommunicator|hchat|hmeet|hmail|hcal|hcontacts|hfoundry|hvoice|htts|hero-blood-launch|heroblood|bloodos)' || true

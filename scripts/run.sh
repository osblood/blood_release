#!/usr/bin/env bash
# Start or stop the minimal local Hero in Blood stack (OpenRouter-only).
set -euo pipefail

BIN_DIR="${HERO_BIN:-$HOME/hero/bin}"
ENV_FILE="${HERO_OPENROUTER_ENV:-$HOME/.config/hero-blood/openrouter.env}"
SERVICES=(hfoundry hplanner hcommunicator)

if [ "${1:-}" = "--stop" ]; then
  for svc in "${SERVICES[@]}"; do
    if [ -x "$BIN_DIR/$svc" ]; then
      echo "==> Stopping $svc"
      "$BIN_DIR/$svc" --stop || true
    fi
  done
  echo "Stopped minimal local Hero services."
  exit 0
fi

_ENV_KEY="${OPENROUTER_API_KEY:-}"
_ENV_BASE="${OPENROUTER_BASE_URL:-}"
_ENV_MODEL="${OPENROUTER_MODEL:-}"
if [ -f "$ENV_FILE" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
fi
if [ -n "$_ENV_KEY" ]; then export OPENROUTER_API_KEY="$_ENV_KEY"; fi
if [ -n "$_ENV_BASE" ]; then export OPENROUTER_BASE_URL="$_ENV_BASE"; fi
if [ -n "$_ENV_MODEL" ]; then export OPENROUTER_MODEL="$_ENV_MODEL"; fi

if [ -z "${OPENROUTER_API_KEY:-}" ]; then
  echo "ERROR: OPENROUTER_API_KEY is not set." >&2
  echo "Copy openrouter.env.example to $ENV_FILE and set OPENROUTER_API_KEY, or export it in your shell." >&2
  exit 1
fi

export OPENROUTER_BASE_URL="${OPENROUTER_BASE_URL:-https://openrouter.ai/api/v1}"
export HERO_AI_PROVIDER="openrouter"

if [ "${1:-}" = "--services-only" ]; then
  SERVICES_ONLY=1
  shift
else
  SERVICES_ONLY=0
fi

for svc in "${SERVICES[@]}"; do
  if [ -x "$BIN_DIR/$svc" ]; then
    echo "==> Starting $svc"
    "$BIN_DIR/$svc" --start
  fi
done

if [ "$SERVICES_ONLY" = 1 ]; then
  echo "Minimal local Hero services started (OpenRouter-only)."
  exit 0
fi

echo "==> Launching Hero Navigator (hnav)"
exec "$BIN_DIR/hnav" "$@"

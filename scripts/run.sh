#!/usr/bin/env bash
# Start or stop the minimal local Hero in Blood stack (OpenRouter-only).
# Safely parses allowlisted keys from openrouter.env as pure data without source/eval,
# and scopes OPENROUTER_API_KEY / OPENROUTER_MODEL strictly to hnav.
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

_CALLER_KEY="${OPENROUTER_API_KEY:-}"
_CALLER_BASE="${OPENROUTER_BASE_URL:-}"
_CALLER_MODEL="${OPENROUTER_MODEL:-}"
unset OPENROUTER_API_KEY OPENROUTER_BASE_URL OPENROUTER_MODEL

_FILE_KEY=""
_FILE_MODEL=""

has_unsafe_env_value() {
  case "$1" in
    *[\'\"\`\$\\\;\|\&\<\>\(\)\{\}\*\?\[:space:]]*) return 0 ;;
    *) return 1 ;;
  esac
}

load_openrouter_env_data() {
  local file="$1"
  [ -f "$file" ] || return 0
  local line key val
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ""|\#*) continue ;;
      *=*)
        key="${line%%=*}"
        val="${line#*=}"
        key="${key#"${key%%[![:space:]]*}"}"
        key="${key%"${key##*[![:space:]]}"}"
        case "$key" in
          OPENROUTER_API_KEY)
            if has_unsafe_env_value "$val"; then
              echo "ERROR: unsafe characters in OPENROUTER_API_KEY in $file" >&2
              return 1
            fi
            _FILE_KEY="$val"
            ;;
          OPENROUTER_MODEL)
            if has_unsafe_env_value "$val"; then
              echo "ERROR: unsafe characters in OPENROUTER_MODEL in $file" >&2
              return 1
            fi
            _FILE_MODEL="$val"
            ;;
          *)
            ;;
        esac
        ;;
      *)
        ;;
    esac
  done < "$file"
}

load_openrouter_env_data "$ENV_FILE"

_OR_KEY="${_CALLER_KEY:-$_FILE_KEY}"
_OR_MODEL="${_CALLER_MODEL:-$_FILE_MODEL}"
if [ "${HERO_OPENROUTER_ALLOW_TEST_HTTP:-}" = "1" ] && [ -n "$_CALLER_BASE" ]; then
  _OR_BASE="$_CALLER_BASE"
else
  _OR_BASE="https://openrouter.ai/api/v1"
fi

if [ -z "$_OR_KEY" ]; then
  echo "ERROR: OPENROUTER_API_KEY is not set." >&2
  echo "Copy openrouter.env.example to $ENV_FILE and set OPENROUTER_API_KEY, or export it in your shell." >&2
  exit 1
fi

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
HNAV_ENV=(
  "OPENROUTER_API_KEY=$_OR_KEY"
  "OPENROUTER_BASE_URL=$_OR_BASE"
  "HERO_AI_PROVIDER=openrouter"
)
if [ -n "$_OR_MODEL" ]; then
  HNAV_ENV+=("OPENROUTER_MODEL=$_OR_MODEL")
fi
exec env "${HNAV_ENV[@]}" "$BIN_DIR/hnav" "$@"

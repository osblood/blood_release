#!/usr/bin/env bash
# Start or stop the local Hero in Blood stack.
# Safely parses allowlisted keys from openrouter.env as pure data without source/eval,
# and scopes OPENROUTER_API_KEY / OPENROUTER_MODEL strictly to hnav.
set -euo pipefail

BIN_DIR="${HERO_BIN:-$HOME/hero/bin}"
ENV_FILE="${HERO_OPENROUTER_ENV:-$HOME/.config/hero-blood/openrouter.env}"
SERVICES=(hbiz hfoundry hplanner hcommunicator)

# Capture caller env values in non-exported locals, then scrub BEFORE all branches.
_CALLER_PROVIDER="${AI_PROVIDER:-}"
_CALLER_KEY="${OPENROUTER_API_KEY:-}"
_CALLER_BASE="${OPENROUTER_BASE_URL:-}"
_CALLER_MODEL="${OPENROUTER_MODEL:-}"
unset AI_PROVIDER OPENROUTER_API_KEY OPENROUTER_BASE_URL OPENROUTER_MODEL

if [ "${1:-}" = "--stop" ]; then
  for svc in "${SERVICES[@]}"; do
    if [ -x "$BIN_DIR/$svc" ]; then
      echo "==> Stopping $svc"
      "$BIN_DIR/$svc" --stop || true
    fi
  done
  echo "Stopped local Hero services."
  exit 0
fi

_FILE_PROVIDER=""
_FILE_KEY=""
_FILE_BASE=""
_FILE_MODEL=""

is_valid_env_value() {
  local val="$1"
  [ -z "$val" ] && return 0
  case "$val" in
    *$'\n'*|*$'\r'*) return 1 ;;
  esac
  [[ "$val" =~ ^[A-Za-z0-9._:/+-]+$ ]]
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
          AI_PROVIDER)
            if ! is_valid_env_value "$val"; then
              echo "ERROR: unsafe characters in AI_PROVIDER in $file" >&2
              return 1
            fi
            _FILE_PROVIDER="$val"
            ;;
          OPENROUTER_API_KEY)
            if ! is_valid_env_value "$val"; then
              echo "ERROR: unsafe characters in OPENROUTER_API_KEY in $file" >&2
              return 1
            fi
            _FILE_KEY="$val"
            ;;
          OPENROUTER_BASE_URL)
            if ! is_valid_env_value "$val"; then
              echo "ERROR: unsafe characters in OPENROUTER_BASE_URL in $file" >&2
              return 1
            fi
            _FILE_BASE="$val"
            ;;
          OPENROUTER_MODEL)
            if ! is_valid_env_value "$val"; then
              echo "ERROR: unsafe characters in OPENROUTER_MODEL in $file" >&2
              return 1
            fi
            _FILE_MODEL="$val"
            ;;
          STT_ENGINE|TTS_ENGINE)
            if ! is_valid_env_value "$val"; then
              echo "ERROR: unsafe characters in $key in $file" >&2
              return 1
            fi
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

if ! is_valid_env_value "$_CALLER_PROVIDER"; then
  echo "ERROR: unsafe characters in caller AI_PROVIDER" >&2
  exit 1
fi
if ! is_valid_env_value "$_CALLER_KEY"; then
  echo "ERROR: unsafe characters in caller OPENROUTER_API_KEY" >&2
  exit 1
fi
if ! is_valid_env_value "$_CALLER_MODEL"; then
  echo "ERROR: unsafe characters in caller OPENROUTER_MODEL" >&2
  exit 1
fi

load_openrouter_env_data "$ENV_FILE"

_AI_PROVIDER="${_CALLER_PROVIDER:-${_FILE_PROVIDER:-openrouter}}"
_OR_KEY="${_CALLER_KEY:-$_FILE_KEY}"
_OR_MODEL="${_CALLER_MODEL:-$_FILE_MODEL}"
if [ "$_AI_PROVIDER" = "custom" ]; then
  _OR_BASE="${_CALLER_BASE:-$_FILE_BASE}"
elif [ "${HERO_OPENROUTER_ALLOW_TEST_HTTP:-}" = "1" ] && [ -n "$_CALLER_BASE" ]; then
  _OR_BASE="$_CALLER_BASE"
else
  _OR_BASE="https://openrouter.ai/api/v1"
fi

if [ "$_AI_PROVIDER" = "custom" ]; then
  if [ -z "$_OR_BASE" ] || [ -z "$_OR_MODEL" ]; then
    echo "ERROR: AI_PROVIDER=custom requires OPENROUTER_BASE_URL and OPENROUTER_MODEL." >&2
    exit 1
  fi
elif [ -z "$_OR_KEY" ]; then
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
  echo "Local Hero services started (AI_PROVIDER=$_AI_PROVIDER)."
  exit 0
fi

echo "==> Launching Hero Navigator (hnav)"
# Export only after all background services are spawned; never pass secrets on argv.
export AI_PROVIDER="$_AI_PROVIDER"
export HERO_AI_PROVIDER="$_AI_PROVIDER"
if [ -n "$_OR_BASE" ]; then
  export OPENROUTER_BASE_URL="$_OR_BASE"
fi
if [ -n "$_CALLER_KEY" ]; then
  export OPENROUTER_API_KEY="$_CALLER_KEY"
fi
if [ -n "$_OR_MODEL" ]; then
  export OPENROUTER_MODEL="$_OR_MODEL"
fi
exec "$BIN_DIR/hnav" "$@"

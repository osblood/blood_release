#!/usr/bin/env bash
# End-to-end verification of the Local Hero in Blood bundle (Standard & Lite)
# in an isolated HOME + isolated PATH_SOCKETS + clean PATH environment without touching host sockets or services.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN="$HERE/run.sh"
BIN_DIR="${HERO_BIN:-$HOME/hero/bin}"
HNAV_BIN="${HERO_HNAV:-$BIN_DIR/hnav}"
LAUNCH_BIN="${HERO_LAUNCH:-$HERE/hero-blood-launch}"
BUNDLE_MODE="${HERO_BUNDLE_MODE:-standard}"

HOST_VAR="${PATH_VAR:-$HOME/hero/var}"
HOST_SOCKETS="${PATH_SOCKETS:-$HOME/hero/var/sockets}"
ISO_BASE="$HOST_VAR/tmp/test_br"
ISO_ROOT="$ISO_BASE/iso"
ISO_HOME="$ISO_BASE/h"
# Keep isolated Unix sockets unified at $ISO_HOME/hero/var/sockets (<108 byte sun_path limit).
ISO_SOCKETS="$ISO_HOME/hero/var/sockets"
ISO_SOCK_ROOT="$ISO_SOCKETS/local"
CLEAN_PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
UI_MCP_BIN="${BLOOD_UI_MCP:-$HOME/hero/bin/blood-ui-mcp}"
LIB_TESTING_DIR="${BLOOD_LIB_TESTING:-$HOME/hero/code/blood_lib/testing}"
HOST_UI_HOME="${BLOOD_UI_HOME:-$HOME/.local/blood-ui}"
LVP_ICD=""
LVP_LIB=""
if [ -z "${VK_DRIVER_FILES:-}" ] && [ -f "$HOST_UI_HOME/lvp_icd.json" ]; then
  LVP_ICD="$HOST_UI_HOME/lvp_icd.json"
  LVP_LIB="$HOST_UI_HOME/root/usr/lib/x86_64-linux-gnu"
fi

HOST_SOCKETS_BEFORE="$(ls -1A "$HOST_SOCKETS/local" 2>/dev/null | LC_ALL=C sort || true)"

rm -rf "$ISO_BASE"
mkdir -p -m 0700 "$ISO_HOME/.screen" "$ISO_HOME/.config/hero-blood"
mkdir -p "$ISO_ROOT" "$ISO_SOCK_ROOT" "$ISO_HOME/.local/state/hero-blood"
# Expose read-only hero_router session socket symlink inside ISO_SOCKETS so blood-ui-mcp --debug works without touching HOST_SOCKETS.
if [ -S "$HOST_SOCKETS/local/hero_router/rpc_bin.sock" ]; then
  mkdir -p "$ISO_SOCK_ROOT/hero_router"
  ln -s "$HOST_SOCKETS/local/hero_router/rpc_bin.sock" "$ISO_SOCK_ROOT/hero_router/rpc_bin.sock"
fi

TEST_PIDS=()

iso_run() {
  env -i \
    HOME="$ISO_HOME" \
    USER="${USER:-$(id -un)}" \
    LOGNAME="${LOGNAME:-$(id -un)}" \
    PATH="$CLEAN_PATH" \
    PATH_ROOT="$ISO_HOME/hero" \
    PATH_VAR="$ISO_HOME/hero/var" \
    PATH_SOCKETS="$ISO_SOCKETS" \
    PATH_BIN="$BIN_DIR" \
    HERO_BIN="$BIN_DIR" \
    XDG_CONFIG_HOME="$ISO_HOME/.config" \
    XDG_STATE_HOME="$ISO_HOME/.local/state" \
    XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}" \
    DISPLAY="${DISPLAY:-}" \
    WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
    DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-}" \
    VK_DRIVER_FILES="${VK_DRIVER_FILES:-}" \
    BLOOD_UI_MCP="$UI_MCP_BIN" \
    SCREENDIR="$ISO_HOME/.screen" \
    "$@"
}

kill_test_processes() {
  set +e
  local pid exe env_dump
  for pid in "${TEST_PIDS[@]:-}"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
  for pid in /proc/[0-9]*; do
    pid="${pid##*/}"
    [ -O "/proc/$pid" ] && [ -r "/proc/$pid/environ" ] || continue
    env_dump="$(cat "/proc/$pid/environ" 2>/dev/null | tr '\0' '\n')" || continue
    if grep -Fxq "HOME=$ISO_HOME" <<<"$env_dump"; then
      exe="$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)"
      case "$exe" in
        "$BIN_DIR"/*|*/screen|*/SCREEN)
          kill "$pid" 2>/dev/null || true
          ;;
      esac
    fi
  done
}

cleanup() {
  set +e
  iso_run bash "$RUN" --stop >/dev/null 2>&1 || true
  kill_test_processes
  rm -rf "$ISO_BASE"
}
trap cleanup EXIT

echo "1. Fail-closed check without OPENROUTER_API_KEY (isolated HOME, clean PATH)"
if iso_run HERO_OPENROUTER_ENV="$ISO_HOME/.config/hero-blood/nonexistent.env" bash "$RUN" --services-only >/dev/null 2>&1; then
  echo "FAIL: run.sh must refuse startup without OPENROUTER_API_KEY" >&2
  exit 1
fi
echo "   PASS: refused startup without OPENROUTER_API_KEY"

echo "1b. Strict allowlist validation in run.sh and hero-blood-launch"
for script_path in "$RUN" "$LAUNCH_BIN"; do
  [ -f "$script_path" ] || continue
  bash -c '
    set -euo pipefail
    eval "$(sed -n "/^is_valid_env_value()/,/^}/p" "$1")"
    for bad in "a b" "a	b" "a;b" "a\$b" "a\"b" "a'\''b" "a\`b" $'\''a\nb'\'' $'\''a\x07b'\''; do
      if is_valid_env_value "$bad"; then
        echo "FAIL: $1 accepted unsafe value: $bad" >&2
        exit 1
      fi
    done
    for good in "" "sk-or-v1-abc_DEF-123" "qwen/qwen4-35b-a3b" "deepseek/deepseek-v4.1-flash" "openai/gpt-4o-mini" "anthropic/claude-sonnet-4:free" "google/gemini-2.0-flash-001+test"; do
      if ! is_valid_env_value "$good"; then
        echo "FAIL: $1 rejected valid value: $good" >&2
        exit 1
      fi
    done
  ' _ "$script_path"
  echo "   PASS: strict allowlist validated for $script_path"
done

echo "2. Safe data-only env parsing & isolated service startup (no key leakage into services)"
cat > "$ISO_HOME/.config/hero-blood/openrouter.env" <<'EOF'
# Data-only config test
OPENROUTER_API_KEY=test-local-e2e-placeholder
OPENROUTER_MODEL=qwen/qwen4-35b-a3b
OPENROUTER_BASE_URL=http://evil.invalid
STT_ENGINE=auto
TTS_ENGINE=auto
EOF
chmod 0600 "$ISO_HOME/.config/hero-blood/openrouter.env"

iso_run HERO_OPENROUTER_ENV="$ISO_HOME/.config/hero-blood/openrouter.env" bash "$RUN" --services-only
sleep 1
for s in blood_business blood_foundry hero_planner blood_communicator; do
  test -S "$ISO_SOCK_ROOT/$s/rpc_bin.sock" || { echo "FAIL: missing $ISO_SOCK_ROOT/$s/rpc_bin.sock" >&2; exit 1; }
  echo "   PASS: live isolated socket $ISO_SOCK_ROOT/$s/rpc_bin.sock"
done

echo "2b. Verify all 4 isolated service sockets respond to live KIND_INFO and KIND_META RPCs"
ISO_SOCK_ROOT="$ISO_SOCK_ROOT" python3 - <<'PY'
import json, os, socket, struct

def rpc_exchange(sock_path, payload):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(5.0)
        s.connect(sock_path)
        s.sendall(struct.pack("<I", len(payload)) + payload)
        hdr = b""
        while len(hdr) < 4:
            chunk = s.recv(4 - len(hdr))
            assert chunk, f"{sock_path} closed early"
            hdr += chunk
        length = struct.unpack("<I", hdr)[0]
        buf = bytearray()
        while len(buf) < length:
            chunk = s.recv(length - len(buf))
            assert chunk, f"{sock_path} truncated body"
            buf.extend(chunk)
        assert len(buf) >= 2 and buf[0] == 0x23, f"{sock_path} unexpected kind: {buf[:4]!r}"
        assert buf[1] == 0, f"{sock_path} error status {buf[1]}: {bytes(buf[2:])!r}"
        return bytes(buf[2:])

def read_varint(buf, pos):
    val = 0
    shift = 0
    while True:
        b = buf[pos]
        pos += 1
        val |= (b & 0x7F) << shift
        if (b & 0x80) == 0:
            return val, pos
        shift += 7

def read_str(buf, pos):
    n, pos = read_varint(buf, pos)
    return buf[pos:pos + n].decode("utf-8"), pos + n

def read_bin(buf, pos):
    n, pos = read_varint(buf, pos)
    return buf[pos:pos + n], pos + n

root = os.environ["ISO_SOCK_ROOT"]
expected = {
    "blood_business": ("crm", "company_list_full"),
    "hero_planner": ("project", "project_list_full"),
    "blood_foundry": ("server", "server_list_repositories"),
    "blood_communicator": ("messages", "conversation_list_full"),
}
for svc, (domain, method) in expected.items():
    sock_path = os.path.join(root, svc, "rpc_bin.sock")
    info_raw = rpc_exchange(sock_path, b"\x2f")
    bits = info_raw[0]
    pos = 1
    _, pos = read_bin(info_raw, pos)      # commit
    _, pos = read_bin(info_raw, pos)      # methods
    svc_name, pos = read_str(info_raw, pos)
    _, pos = read_str(info_raw, pos)      # problem
    svc_ver, pos = read_str(info_raw, pos)
    ready = (bits & 1) != 0
    assert ready, f"{svc} ServiceInfo ready=false"
    assert svc_name == svc, f"expected name {svc}, got {svc_name}"
    api_raw = rpc_exchange(sock_path, b"\x26\x01")
    api_json = json.loads(api_raw.decode("utf-8"))
    assert domain in api_json, f"{svc} missing domain {domain} in META_API"
    methods = [m.get("name") for m in api_json[domain].get("methods", [])]
    assert any(m == method or m == f"{domain}.{method}" for m in methods), f"{svc}.{domain} missing {method}: {methods[:10]}"
    print(f"   PASS: {svc} v{svc_ver} live RPC INFO + META_API ({domain}.{method}) verified")
PY

# Verify none of the isolated services were spawned from host ~/hero/bin or received OPENROUTER_API_KEY
for svc in hbiz hfoundry hplanner hcommunicator; do
  found_pid=""
  for p in /proc/[0-9]*; do
    p="${p##*/}"
    [ -O "/proc/$p" ] && [ -r "/proc/$p/environ" ] || continue
    env_dump="$(cat "/proc/$p/environ" 2>/dev/null | tr '\0' '\n')" || continue
    if grep -Fxq "HOME=$ISO_HOME" <<<"$env_dump"; then
      exe="$(readlink -f "/proc/$p/exe" 2>/dev/null || true)"
      if [ "$exe" = "$BIN_DIR/$svc" ]; then
        found_pid="$p"
        if grep -Eq '^(OPENROUTER_API_KEY|OPENROUTER_MODEL|OPENROUTER_BASE_URL)=' <<<"$env_dump"; then
          echo "FAIL: $svc (pid $p) inherited OpenRouter env var" >&2
          exit 1
        fi
      fi
    fi
  done
  test -n "$found_pid" || { echo "FAIL: $svc not running from extracted bundle $BIN_DIR" >&2; exit 1; }
  echo "   PASS: $svc (pid $found_pid) runs from $BIN_DIR with zero OpenRouter key env"
done

echo "3. Verify hnav resolves sibling binary from extracted bundle (NOT host ~/hero/bin) and voice binaries exist"
test -x "$BIN_DIR/hvoice" || { echo "FAIL: missing $BIN_DIR/hvoice" >&2; exit 1; }
test -x "$BIN_DIR/htts" || { echo "FAIL: missing $BIN_DIR/htts" >&2; exit 1; }
LAUNCH_OUT="$(iso_run "$HNAV_BIN" --open-office)"
echo "   $LAUNCH_OUT"
OFF_PID="$(printf '%s\n' "$LAUNCH_OUT" | sed -n 's/.*pid \([0-9][0-9]*\).*/\1/p')"
test -n "$OFF_PID" || { echo "FAIL: could not parse hoffice PID from: $LAUNCH_OUT" >&2; exit 1; }
TEST_PIDS+=("$OFF_PID")
OFF_EXE="$(readlink -f "/proc/$OFF_PID/exe" 2>/dev/null || true)"
test "$OFF_EXE" = "$(readlink -f "$BIN_DIR/hoffice")" || {
  echo "FAIL: hnav launched '$OFF_EXE' instead of sibling '$BIN_DIR/hoffice'" >&2
  exit 1
}
echo "   PASS: hnav launched sibling $OFF_EXE (and hvoice + htts present)"
kill "$OFF_PID" 2>/dev/null || true

if [ "$BUNDLE_MODE" = "standard" ] && [ -d "$(dirname "$BIN_DIR")/share/voice" ]; then
  echo "3b. Offline TTS -> STT round-trip using bundled share/voice models (zero network)"
  BUNDLE_VOICE="$(cd "$(dirname "$BIN_DIR")/share/voice" && pwd)"
  TTS_WAV="$ISO_ROOT/offline_roundtrip.wav"
  iso_run HERO_VOICE_MODELS_DIR="$BUNDLE_VOICE" "$BIN_DIR/htts" "Hello from Blood OS. Everything runs offline." -o "$TTS_WAV"
  test -s "$TTS_WAV" || { echo "FAIL: htts produced empty WAV" >&2; exit 1; }
  STT_OUT="$(iso_run HERO_VOICE_MODELS_DIR="$BUNDLE_VOICE" "$BIN_DIR/hvoice" --file "$TTS_WAV" --lang en --paragraphs)"
  echo "   Transcript: $STT_OUT"
  grep -qi "Hello from Blood OS" <<<"$STT_OUT" || { echo "FAIL: unexpected STT output: $STT_OUT" >&2; exit 1; }
  echo "   PASS: offline htts -> hvoice round-trip succeeded"
fi

echo "4. Verify extracted hnav launches and renders cleanly via --debug in isolated sockets ($HNAV_BIN)"
ISO_HOME="$ISO_HOME" ISO_SOCKETS="$ISO_SOCKETS" CLEAN_PATH="$CLEAN_PATH" BIN_DIR="$BIN_DIR" HNAV_BIN="$HNAV_BIN" \
  UI_MCP_BIN="$UI_MCP_BIN" LIB_TESTING_DIR="$LIB_TESTING_DIR" LVP_ICD="$LVP_ICD" LVP_LIB="$LVP_LIB" python3 - <<'PY'
import os, sys
sys.path.insert(0, os.environ["LIB_TESTING_DIR"])
from blood_ui import Ui

iso_home = os.environ["ISO_HOME"]
iso_sockets = os.environ["ISO_SOCKETS"]
clean_path = os.environ["CLEAN_PATH"]
bin_dir = os.environ["BIN_DIR"]
hnav_bin = os.environ["HNAV_BIN"]
vk_driver = os.environ.get("VK_DRIVER_FILES") or os.environ.get("LVP_ICD", "")
lvp_lib = os.environ.get("LVP_LIB", "")
before = [
    "env", "-i",
    f"HOME={iso_home}",
    f"USER={os.environ.get('USER', 'user')}",
    f"LOGNAME={os.environ.get('LOGNAME', 'user')}",
    f"PATH={clean_path}",
    f"PATH_ROOT={iso_home}/hero",
    f"PATH_VAR={iso_home}/hero/var",
    f"PATH_SOCKETS={iso_sockets}",
    f"PATH_BIN={bin_dir}",
    f"HERO_BIN={bin_dir}",
    f"XDG_CONFIG_HOME={iso_home}/.config",
    f"XDG_STATE_HOME={iso_home}/.local/state",
    f"XDG_RUNTIME_DIR={os.environ.get('XDG_RUNTIME_DIR', '')}",
    f"DISPLAY={os.environ.get('DISPLAY', '')}",
    f"WAYLAND_DISPLAY={os.environ.get('WAYLAND_DISPLAY', '')}",
    f"DBUS_SESSION_BUS_ADDRESS={os.environ.get('DBUS_SESSION_BUS_ADDRESS', '')}",
    f"VK_DRIVER_FILES={vk_driver}",
    f"SCREENDIR={iso_home}/.screen",
]
if lvp_lib:
    before.append(f"LD_LIBRARY_PATH={lvp_lib}")
ui = Ui(before=before)
win = "test_e2e"
try:
    ui("ui_start", window=win, command=[hnav_bin])
    ui("ui_wait", window=win, find="Welcome to Blood OS", seconds=10)
    ui("ui_wait", window=win, find="Qwen 4", seconds=5)
    ui("ui_wait", window=win, find="Switch to Local AI", seconds=5)
    ui("ui_click", window=win, on="Switch to Local AI")
    ui("ui_wait", window=win, find="Recommended minimum: Qwen 4 35B", seconds=5)
    ui("ui_wait", window=win, find="Read aloud", seconds=5)
    chk = ui("ui_check", window=win)
    print("   hnav settings ui_check:", chk)
    assert "no faults found" in chk, f"hnav settings layout faults: {chk}"
    ui("ui_click", window=win, on="Desktop")
    ui("ui_wait", window=win, find="Open Blood Business", seconds=5)
    chk_desk = ui("ui_check", window=win)
    print("   hnav desktop ui_check:", chk_desk)
    assert "no faults found" in chk_desk, f"hnav desktop layout faults: {chk_desk}"
    ui("ui_click", window=win, on="Open Blood Business")
    ui("ui_wait", window=win, find="Business", seconds=8)
    biz_elems = ui("ui_elements", window=win)
    assert "Opened offline preview" not in biz_elems, f"Expected live Business happ, got offline preview:\n{biz_elems[:600]}"
    assert "Blood 0.0.25" not in biz_elems, f"Expected live Business happ, got 0.0.25 mock:\n{biz_elems[:600]}"
    ui("ui_key", window=win, keys=["ctrl+/"])
    ui("ui_wait", window=win, find="Close Ask AI drawer", seconds=5)
    chk_tab = ui("ui_check", window=win)
    print("   hnav tab + drawer ui_check:", chk_tab)
    assert "no faults found" in chk_tab, f"hnav tab+drawer faults: {chk_tab}"
    ui("ui_key", window=win, keys=["ctrl+/"])
    ui("ui_click", window=win, on="Desktop")
    ui("ui_wait", window=win, find="Open Blood Planner", seconds=5)
    ui("ui_click", window=win, on="Open Blood Planner")
    ui("ui_wait", window=win, find="Planner", seconds=8)
    plan_elems = ui("ui_elements", window=win)
    assert "Opened offline preview" not in plan_elems, f"Expected live Planner happ, got offline preview:\n{plan_elems[:600]}"
    assert "Blood 0.0.25" not in plan_elems, f"Expected live Planner happ, got 0.0.25 mock:\n{plan_elems[:600]}"
    assert os.path.exists(f"{iso_home}/hero/var/sockets/local/ui_{win}/rpc_bin.sock") or os.path.exists(f"{iso_sockets}/local/ui_{win}/rpc_bin.sock"), "debug socket missing from isolated sockets"
finally:
    try: ui("ui_stop", window=win)
    except Exception: pass
PY

if [ -x "$LAUNCH_BIN" ]; then
  echo "5. Verify hero-blood-launch opens hnav in isolated HOME without openrouter.env ($LAUNCH_BIN)"
  iso_run bash "$RUN" --stop >/dev/null 2>&1 || true
  rm -f "$ISO_SOCK_ROOT"/blood_*/rpc_bin.sock "$ISO_SOCK_ROOT"/hero_*/rpc_bin.sock
  LAUNCH_SNAP="$ISO_ROOT/launch_settings.png"
  iso_run \
    VK_DRIVER_FILES="${VK_DRIVER_FILES:-$LVP_ICD}" \
    LD_LIBRARY_PATH="$LVP_LIB" \
    HERO_OPENROUTER_ENV="$ISO_HOME/.config/hero-blood/nonexistent.env" \
    "$LAUNCH_BIN" --scene settings --snap "$LAUNCH_SNAP"
  test -s "$LAUNCH_SNAP" || { echo "FAIL: hero-blood-launch did not render settings snapshot" >&2; exit 1; }
  echo "   PASS: hero-blood-launch rendered settings snapshot ($LAUNCH_SNAP) without openrouter.env"
  for s in blood_business blood_foundry hero_planner blood_communicator; do
    test -S "$ISO_SOCK_ROOT/$s/rpc_bin.sock" || { echo "FAIL: missing $ISO_SOCK_ROOT/$s/rpc_bin.sock after hero-blood-launch" >&2; exit 1; }
  done
  for svc in hbiz hfoundry hplanner hcommunicator; do
    for p in /proc/[0-9]*; do
      p="${p##*/}"
      [ -O "/proc/$p" ] && [ -r "/proc/$p/environ" ] || continue
      env_dump="$(cat "/proc/$p/environ" 2>/dev/null | tr '\0' '\n')" || continue
      if grep -Fxq "HOME=$ISO_HOME" <<<"$env_dump"; then
        exe="$(readlink -f "/proc/$p/exe" 2>/dev/null || true)"
        if [ "$exe" = "$BIN_DIR/$svc" ]; then
          if grep -Eq '^(OPENROUTER_API_KEY|OPENROUTER_MODEL|OPENROUTER_BASE_URL)=' <<<"$env_dump"; then
            echo "FAIL: $svc (pid $p) started by hero-blood-launch inherited OpenRouter env var" >&2
            exit 1
          fi
        fi
      fi
    done
  done
  echo "   PASS: hero-blood-launch started isolated services with zero OpenRouter key env"
fi

echo "6. Verify AI_PROVIDER=custom starts cleanly without OPENROUTER_API_KEY and scrubs AI_PROVIDER/OPENROUTER_* from services"
iso_run bash "$RUN" --stop >/dev/null 2>&1 || true
cat > "$ISO_HOME/.config/hero-blood/openrouter.env" <<'EOF'
AI_PROVIDER=custom
OPENROUTER_API_KEY=
OPENROUTER_BASE_URL=http://localhost:11434/v1
OPENROUTER_MODEL=qwen4-35b-a3b
STT_ENGINE=auto
TTS_ENGINE=auto
EOF
chmod 0600 "$ISO_HOME/.config/hero-blood/openrouter.env"
iso_run HERO_OPENROUTER_ENV="$ISO_HOME/.config/hero-blood/openrouter.env" bash "$RUN" --services-only
sleep 1
for svc in hbiz hfoundry hplanner hcommunicator; do
  for p in /proc/[0-9]*; do
    p="${p##*/}"
    [ -O "/proc/$p" ] && [ -r "/proc/$p/environ" ] || continue
    env_dump="$(cat "/proc/$p/environ" 2>/dev/null | tr '\0' '\n')" || continue
    if grep -Fxq "HOME=$ISO_HOME" <<<"$env_dump"; then
      exe="$(readlink -f "/proc/$p/exe" 2>/dev/null || true)"
      if [ "$exe" = "$BIN_DIR/$svc" ]; then
        if grep -Eq '^(AI_PROVIDER|OPENROUTER_API_KEY|OPENROUTER_MODEL|OPENROUTER_BASE_URL)=' <<<"$env_dump"; then
          echo "FAIL: $svc (pid $p) inherited AI env var" >&2
          exit 1
        fi
      fi
    fi
  done
done
echo "   PASS: AI_PROVIDER=custom services started without API key and zero AI env leakage"

if [ -x "$LAUNCH_BIN" ]; then
  echo "6b. Verify self-update outdated Marketplace app detection, --no-apps, and resilient refresh"
  mkdir -p "$ISO_ROOT/upd_unit"
  cat > "$ISO_ROOT/upd_unit/installed.json" <<'EOF'
{"schema_version":1,"apps":[{"id":"photo","name":"Blood Photo","category":"Creative","version":"0.1.15","bins":["hphoto","hphoto_ui"],"launch_bin":"hphoto_ui","sha256":"abc"},{"id":"cad","name":"Blood CAD","category":"Creative","version":"0.1.20","bins":["hcad","hcad_ui"],"launch_bin":"hcad_ui","sha256":"def"},{"id":"communicator","name":"Blood Communicator","category":"Core","version":"0.1.15","bins":["hcommunicator","hchat"],"launch_bin":"hchat","sha256":"ghi"}]}
EOF
  cat > "$ISO_ROOT/upd_unit/installed-apps.json" <<'EOF'
{
  "schema_version": 1,
  "apps": [
    {"id": "vector", "name": "Blood Vector", "category": "Creative", "version": "0.1.18", "bins": ["hvector", "hvector_ui"], "launch_bin": "hvector_ui", "sha256": "jkl"},
    {"id": "mail", "name": "Blood Mail", "category": "Core", "version": "0.1.15", "bins": ["hmail"], "launch_bin": "hmail", "sha256": "mno"}
  ]
}
EOF
  cat > "$ISO_ROOT/upd_unit/apps-manifest.json" <<'EOF'
{
  "schema_version": 1,
  "release_version": "0.1.20",
  "apps": [
    {"id": "photo", "name": "Blood Photo", "category": "Creative", "version": "0.1.20", "bins": ["hphoto", "hphoto_ui"], "launch_bin": "hphoto_ui", "bundled_in_os": false, "platforms": {"linux_x86_64": {"asset": "app-photo.tar.gz", "url": "http://127.0.0.1/app-photo.tar.gz", "sha256": "0", "size_bytes": 10}}},
    {"id": "cad", "name": "Blood CAD", "category": "Creative", "version": "0.1.20", "bins": ["hcad", "hcad_ui"], "launch_bin": "hcad_ui", "bundled_in_os": false, "platforms": {"linux_x86_64": {"asset": "app-cad.tar.gz", "url": "http://127.0.0.1/app-cad.tar.gz", "sha256": "0", "size_bytes": 10}}},
    {"id": "vector", "name": "Blood Vector", "category": "Creative", "version": "0.1.20", "bins": ["hvector", "hvector_ui"], "launch_bin": "hvector_ui", "bundled_in_os": false, "platforms": {"linux_x86_64": {"asset": "app-vector.tar.gz", "url": "http://127.0.0.1/app-vector.tar.gz", "sha256": "0", "size_bytes": 10}}},
    {"id": "communicator", "name": "Blood Communicator", "category": "Core", "version": "0.1.20", "bins": ["hcommunicator", "hchat"], "launch_bin": "hchat", "bundled_in_os": true, "platforms": {"linux_x86_64": {"asset": "app-comm.tar.gz", "url": "http://127.0.0.1/app-comm.tar.gz", "sha256": "0", "size_bytes": 10}}},
    {"id": "mail", "name": "Blood Mail", "category": "Core", "version": "0.1.20", "bins": ["hmail"], "launch_bin": "hmail", "bundled_in_os": true, "platforms": {"linux_x86_64": {"asset": "app-mail.tar.gz", "url": "http://127.0.0.1/app-mail.tar.gz", "sha256": "0", "size_bytes": 10}}}
  ]
}
EOF
  OUTDATED_UNIT="$(bash -c '
    set -euo pipefail
    eval "$(sed -n "/^collect_outdated_installed_apps()/,/^}/p" "$1")"
    collect_outdated_installed_apps "0.1.20" "$2/apps-manifest.json" "linux_x86_64" "$2/installed.json" "$2/installed-apps.json" "$2/nonexistent.json"
  ' _ "$LAUNCH_BIN" "$ISO_ROOT/upd_unit" | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  test "$OUTDATED_UNIT" = "photo vector" || {
    echo "FAIL: expected outdated list 'photo vector', got '$OUTDATED_UNIT'" >&2
    exit 1
  }
  echo "   PASS: outdated-app detector matched 'photo vector' and excluded bundled/current apps"

  # Build mock 0.1.20 portable OS tarball + app-photo-0.1.20 tarball served on 127.0.0.1
  UPD_SRV="$ISO_ROOT/upd_srv"
  UPD_OPT="$ISO_HOME/.local/opt/hero-blood"
  mkdir -p "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/bin" "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/share/voice" "$UPD_SRV/photo/bin" "$UPD_OPT/bin" "$UPD_OPT/share/voice" "$ISO_HOME/.local/share/hero-blood" "$ISO_HOME/hero/var/apps" "$ISO_HOME/hero/bin"
  install -m 0755 "$LAUNCH_BIN" "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/hero-blood-launch"
  install -m 0755 "$LAUNCH_BIN" "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/bin/hero-blood-launch"
  printf '#!/bin/sh\necho "Blood OS v0.1.20"\n' > "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/bin/hnav"
  chmod +x "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/bin/hnav"
  printf '0.1.20\n' > "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/VERSION"
  printf 'voice-stub\n' > "$UPD_SRV/stage/hero-blood-0.1.20-linux-x86_64/share/voice/en-es-it-pt.tzf.gz"
  tar -C "$UPD_SRV/stage" -czf "$UPD_SRV/hero-blood-0.1.20-linux-x86_64.tar.gz" "hero-blood-0.1.20-linux-x86_64"

  printf '#!/bin/sh\necho "hphoto 0.1.20"\n' > "$UPD_SRV/photo/bin/hphoto"
  printf '#!/bin/sh\necho "hphoto_ui 0.1.20"\n' > "$UPD_SRV/photo/bin/hphoto_ui"
  chmod +x "$UPD_SRV/photo/bin/hphoto" "$UPD_SRV/photo/bin/hphoto_ui"
  printf 'Apache-2.0\n' > "$UPD_SRV/photo/LICENSE"
  printf '{"id":"photo","version":"0.1.20"}\n' > "$UPD_SRV/photo/app.json"
  tar -C "$UPD_SRV/photo" -czf "$UPD_SRV/app-photo-0.1.20-linux-x86_64.tar.gz" bin LICENSE app.json

  (cd "$UPD_SRV" && sha256sum hero-blood-0.1.20-linux-x86_64.tar.gz > SHA256SUMS.txt)
  PHOTO_SHA="$(sha256sum "$UPD_SRV/app-photo-0.1.20-linux-x86_64.tar.gz" | awk '{print $1}')"
  PHOTO_SZ="$(wc -c < "$UPD_SRV/app-photo-0.1.20-linux-x86_64.tar.gz" | tr -d '[:space:]')"

  # Initial 0.1.15 installation
  install -m 0755 "$LAUNCH_BIN" "$UPD_OPT/hero-blood-launch"
  install -m 0755 "$LAUNCH_BIN" "$UPD_OPT/bin/hero-blood-launch"
  printf '#!/bin/sh\necho "Blood OS v0.1.15"\n' > "$UPD_OPT/bin/hnav"
  chmod +x "$UPD_OPT/bin/hnav"
  printf '0.1.15\n' > "$UPD_OPT/VERSION"
  printf 'voice-stub\n' > "$UPD_OPT/share/voice/en-es-it-pt.tzf.gz"
  printf '#!/bin/sh\necho "hphoto_ui 0.1.15"\n' > "$ISO_HOME/hero/bin/hphoto_ui"
  chmod +x "$ISO_HOME/hero/bin/hphoto_ui"
  cat > "$ISO_HOME/.local/share/hero-blood/installed-apps.json" <<'EOF'
{"schema_version":1,"apps":[{"id":"photo","name":"Blood Photo","category":"Creative","version":"0.1.15","bins":["hphoto","hphoto_ui"],"launch_bin":"hphoto_ui","sha256":"old"}]}
EOF

  UPD_PORT_FILE="$UPD_SRV/port"
  python3 - "$UPD_SRV" "$UPD_PORT_FILE" <<'PY' &
import functools, http.server, socketserver, sys
dir_path, port_file = sys.argv[1:3]
class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format, *args):
        pass
handler = functools.partial(QuietHandler, directory=dir_path)
with socketserver.TCPServer(("127.0.0.1", 0), handler) as httpd:
    with open(port_file, "w") as f:
        f.write(str(httpd.server_address[1]))
    httpd.serve_forever()
PY
  UPD_SRV_PID=$!
  TEST_PIDS+=("$UPD_SRV_PID")
  for _ in $(seq 1 40); do
    [ -s "$UPD_PORT_FILE" ] && break
    sleep 0.05
  done
  UPD_PORT="$(cat "$UPD_PORT_FILE")"
  UPD_BASE_URL="http://127.0.0.1:${UPD_PORT}"

  cat > "$UPD_SRV/apps-manifest.json" <<EOF
{
  "schema_version": 1,
  "release_version": "0.1.20",
  "base_url": "${UPD_BASE_URL}",
  "apps": [
    {
      "id": "photo",
      "name": "Blood Photo",
      "category": "Creative",
      "summary": "Photo editor",
      "version": "0.1.20",
      "bins": ["hphoto", "hphoto_ui"],
      "launch_bin": "hphoto_ui",
      "bundled_in_os": false,
      "platforms": {
        "linux_x86_64": {
          "asset": "app-photo-0.1.20-linux-x86_64.tar.gz",
          "url": "${UPD_BASE_URL}/app-photo-0.1.20-linux-x86_64.tar.gz",
          "sha256": "${PHOTO_SHA}",
          "size_bytes": ${PHOTO_SZ}
        }
      }
    },
    {
      "id": "vector",
      "name": "Blood Vector",
      "category": "Creative",
      "summary": "Vector editor",
      "version": "0.1.20",
      "bins": ["hvector", "hvector_ui"],
      "launch_bin": "hvector_ui",
      "bundled_in_os": false,
      "platforms": {
        "linux_x86_64": {
          "asset": "app-vector-0.1.20-linux-x86_64.tar.gz",
          "url": "${UPD_BASE_URL}/app-vector-0.1.20-linux-x86_64.tar.gz",
          "sha256": "deadbeef",
          "size_bytes": 100
        }
      }
    }
  ]
}
EOF

  # 1) --no-apps skips Marketplace app refresh
  iso_run BLOOD_BASE_URL="$UPD_BASE_URL" BLOOD_VERSION="v0.1.20" BLOOD_PORTABLE=1 \
    "$UPD_OPT/hero-blood-launch" self-update --no-apps >/dev/null
  test "$(cat "$UPD_OPT/VERSION")" = "0.1.20"
  grep -q '0.1.15' <<<"$("$ISO_HOME/hero/bin/hphoto_ui")" || { echo "FAIL: --no-apps refreshed hphoto_ui unexpectedly" >&2; exit 1; }
  echo "   PASS: self-update --no-apps upgraded core OS while skipping Marketplace apps"

  # 2) Automatic refresh updates photo and warns cleanly if vector fails
  printf '0.1.15\n' > "$UPD_OPT/VERSION"
  cat > "$ISO_HOME/.local/share/hero-blood/installed-apps.json" <<'EOF'
{"schema_version":1,"apps":[{"id":"photo","name":"Blood Photo","category":"Creative","version":"0.1.15","bins":["hphoto","hphoto_ui"],"launch_bin":"hphoto_ui","sha256":"old"},{"id":"vector","name":"Blood Vector","category":"Creative","version":"0.1.15","bins":["hvector","hvector_ui"],"launch_bin":"hvector_ui","sha256":"old"}]}
EOF
  UPD_OUT="$(iso_run BLOOD_BASE_URL="$UPD_BASE_URL" BLOOD_VERSION="v0.1.20" BLOOD_PORTABLE=1 \
    "$UPD_OPT/hero-blood-launch" self-update 2>&1)"
  grep -q "Refreshing 2 installed Marketplace app(s): photo vector" <<<"$UPD_OUT" || { echo "FAIL: missing refresh message:\n$UPD_OUT" >&2; exit 1; }
  grep -q "Updated Blood OS to v0.1.20" <<<"$UPD_OUT" || { echo "FAIL: missing core update message:\n$UPD_OUT" >&2; exit 1; }
  grep -q "WARN: failed to refresh Marketplace app 'vector'" <<<"$UPD_OUT" || { echo "FAIL: missing resilient warning for vector:\n$UPD_OUT" >&2; exit 1; }
  grep -q 'hphoto_ui 0.1.20' <<<"$("$ISO_HOME/hero/bin/hphoto_ui")" || { echo "FAIL: hphoto_ui was not refreshed to 0.1.20" >&2; exit 1; }
  grep -Eq '"version":[[:space:]]*"0\.1\.20"' "$ISO_HOME/hero/var/apps/installed.json" || { echo "FAIL: installed.json did not record photo 0.1.20" >&2; exit 1; }
  grep -Eq '"version":[[:space:]]*"0\.1\.20"' "$ISO_HOME/.local/share/hero-blood/installed-apps.json" || { echo "FAIL: installed-apps.json did not sync photo 0.1.20" >&2; exit 1; }

  kill "$UPD_SRV_PID" 2>/dev/null || true
  echo "   PASS: self-update refreshed outdated Marketplace app (photo) and tolerated missing app (vector)"
fi

echo "7. Clean shutdown of isolated test services via run.sh --stop & host socket untouched check"
iso_run OPENROUTER_API_KEY=should-be-scrubbed-before-stop bash "$RUN" --stop

HOST_SOCKETS_AFTER="$(ls -1A "$HOST_SOCKETS/local" 2>/dev/null | LC_ALL=C sort || true)"
test "$HOST_SOCKETS_BEFORE" = "$HOST_SOCKETS_AFTER" || {
  echo "FAIL: host $HOST_SOCKETS/local changed during isolated E2E!" >&2
  exit 1
}
test ! -e "$HOST_SOCKETS/local/ui_test_minimal_hero_e2e" || { echo "FAIL: host ui_test_minimal_hero_e2e exists!" >&2; exit 1; }
test ! -e "$HOST_SOCKETS/local/ui_test_minimal_launch_e2e" || { echo "FAIL: host ui_test_minimal_launch_e2e exists!" >&2; exit 1; }
echo "   PASS: zero host $HOST_SOCKETS/local entries touched"
echo "PASS: Local Hero in Blood E2E green"

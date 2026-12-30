#!/usr/bin/env bash
# End-to-end verification of the Minimal Local Hero in Blood bundle (OpenRouter-only).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN="$HERE/run.sh"
BIN_DIR="${HERO_BIN:-$HOME/hero/bin}"
HNAV_BIN="${HERO_HNAV:-$BIN_DIR/hnav}"
LAUNCH_BIN="${HERO_LAUNCH:-$HERE/hero-blood-launch}"
SOCK_ROOT="${PATH_SOCKETS:-$HOME/hero/var/sockets}/local"

cleanup() {
  bash "$RUN" --stop >/dev/null 2>&1 || true
  for svc in hfoundry hplanner hcommunicator; do
    if [ -x "$BIN_DIR/$svc" ]; then
      "$BIN_DIR/$svc" --delete >/dev/null 2>&1 || true
    fi
  done
}
trap cleanup EXIT

echo "1. Fail-closed check without OPENROUTER_API_KEY"
if env -u OPENROUTER_API_KEY HERO_OPENROUTER_ENV=/nonexistent/openrouter.env bash "$RUN" --services-only >/dev/null 2>&1; then
  echo "FAIL: run.sh must refuse startup without OPENROUTER_API_KEY" >&2
  exit 1
fi
echo "   PASS: refused startup without OPENROUTER_API_KEY"

echo "2. Start minimal local services via run.sh --services-only"
HERO_OPENROUTER_ENV=/nonexistent/openrouter.env OPENROUTER_API_KEY="test-local-e2e-placeholder" bash "$RUN" --services-only
sleep 1
for s in blood_foundry blood_planner blood_communicator; do
  test -S "$SOCK_ROOT/$s/rpc_bin.sock" || { echo "FAIL: missing $SOCK_ROOT/$s/rpc_bin.sock" >&2; exit 1; }
  echo "   PASS: live socket $SOCK_ROOT/$s/rpc_bin.sock"
done

echo "3. Verify hnav launches and renders cleanly via --debug ($HNAV_BIN)"
HERO_HNAV="$HNAV_BIN" python3 - <<'PY'
import os, sys
from pathlib import Path
sys.path.insert(0, str(Path.home() / "hero/code/blood_lib/testing"))
from blood_ui import Ui

hnav_bin = os.environ["HERO_HNAV"]
ui = Ui()
win = "test_minimal_hero_e2e"
try:
    ui("ui_start", window=win, command=[hnav_bin])
    ui("ui_wait", window=win, find="Marketplace", seconds=10)
    chk = ui("ui_check", window=win)
    print("   hnav ui_check:", chk)
    assert "no faults found" in chk, f"hnav layout faults: {chk}"
finally:
    try: ui("ui_stop", window=win)
    except Exception: pass
PY

if [ -x "$LAUNCH_BIN" ]; then
  echo "4. Verify hero-blood-launch opens hnav even without openrouter.env ($LAUNCH_BIN)"
  HERO_LAUNCH="$LAUNCH_BIN" python3 - <<'PY'
import os, sys
from pathlib import Path
sys.path.insert(0, str(Path.home() / "hero/code/blood_lib/testing"))
from blood_ui import Ui

launch_bin = os.environ["HERO_LAUNCH"]
ui = Ui()
win = "test_minimal_launch_e2e"
try:
    ui("ui_start", window=win, command=["/usr/bin/env", "HERO_OPENROUTER_ENV=/nonexistent/openrouter.env", launch_bin])
    ui("ui_wait", window=win, find="Marketplace", seconds=10)
    chk = ui("ui_check", window=win)
    print("   hero-blood-launch ui_check:", chk)
    assert "no faults found" in chk, f"hero-blood-launch layout faults: {chk}"
finally:
    try: ui("ui_stop", window=win)
    except Exception: pass
PY
fi

echo "5. Clean shutdown via run.sh --stop"
bash "$RUN" --stop
echo "PASS: Minimal Local Hero E2E green"

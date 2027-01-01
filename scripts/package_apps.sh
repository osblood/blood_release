#!/usr/bin/env bash
# Package standalone per-app binary tarballs and generate apps-manifest.json (Apache-2.0).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.20}"
BIN_DIR="${HERO_BIN:-${PATH_BIN:-$HOME/hero/bin}}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
STAGE_APPS="${STAGE_APPS:-$ROOT_DIR/target/stage-apps}"
APPS_TOML="${APPS_TOML:-$ROOT_DIR/apps.toml}"
BASE_URL="${HERO_RELEASE_BASE_URL:-https://github.com/osblood/blood_release/releases/download/v${VERSION}}"

TARGET_PLATFORM="${TARGET_PLATFORM:-}"
if [ -n "$TARGET_PLATFORM" ]; then
  case "$TARGET_PLATFORM" in
    linux-x86_64|linux_x86_64)
      PLATFORM_KEY="linux_x86_64"
      PLATFORM_DASH="linux-x86_64"
      ;;
    macos-arm64|macos_arm64)
      PLATFORM_KEY="macos_arm64"
      PLATFORM_DASH="macos-arm64"
      ;;
    *)
      echo "ERROR: unsupported TARGET_PLATFORM='$TARGET_PLATFORM' (expected linux-x86_64 or macos-arm64)" >&2
      exit 1
      ;;
  esac
else
  HOST_OS="$(uname -s)"
  HOST_ARCH="$(uname -m)"
  if [ "$HOST_OS" = "Darwin" ]; then
    PLATFORM_KEY="macos_arm64"
    PLATFORM_DASH="macos-arm64"
  else
    PLATFORM_KEY="linux_x86_64"
    PLATFORM_DASH="linux-x86_64"
  fi
fi

if [ "${1:-}" = "--merge-manifests" ]; then
  if [ "$#" -ne 4 ]; then
    echo "Usage: $0 --merge-manifests <base.json> <overlay.json> <out.json>" >&2
    exit 1
  fi
  python3 - "$2" "$3" "$4" <<'PY'
import json, sys
base_path, overlay_path, out_path = sys.argv[1:4]
with open(base_path, "r", encoding="utf-8") as f:
    base = json.load(f)
with open(overlay_path, "r", encoding="utf-8") as f:
    overlay = json.load(f)

by_id = {a["id"]: a for a in base.get("apps", [])}
order = [a["id"] for a in base.get("apps", [])]

for oa in overlay.get("apps", []):
    aid = oa["id"]
    if aid not in by_id:
        by_id[aid] = oa
        order.append(aid)
    else:
        existing = by_id[aid]
        existing_plats = existing.setdefault("platforms", {})
        for pk, pv in oa.get("platforms", {}).items():
            existing_plats[pk] = pv
        if not existing.get("summary") and oa.get("summary"):
            existing["summary"] = oa["summary"]

merged = {
    "schema_version": base.get("schema_version", 1),
    "release_version": overlay.get("release_version") or base.get("release_version"),
    "base_url": overlay.get("base_url") or base.get("base_url"),
    "apps": [by_id[aid] for aid in order],
}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(merged, f, indent=2)
    f.write("\n")
print(f"Merged {len(merged['apps'])} apps into {out_path}")
PY
  exit 0
fi

STRICT=0
if [ "${1:-}" = "--strict" ]; then
  STRICT=1
fi

mkdir -p "$DIST_DIR"
rm -rf "$STAGE_APPS"
mkdir -p "$STAGE_APPS"

python3 - "$APPS_TOML" "$BIN_DIR" "$DIST_DIR" "$STAGE_APPS" "$ROOT_DIR/LICENSE" "$VERSION" "$PLATFORM_KEY" "$PLATFORM_DASH" "$BASE_URL" "$STRICT" <<'PY'
import hashlib
import json
import os
import shutil
import subprocess
import sys

try:
    import tomllib
except ModuleNotFoundError:
    tomllib = None

(
    apps_toml,
    bin_dir,
    dist_dir,
    stage_apps,
    license_path,
    version,
    platform_key,
    platform_dash,
    base_url,
    strict_str,
) = sys.argv[1:11]
strict = strict_str == "1"


def parse_simple_toml(text):
    apps = []
    cur = None
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line == "[[apps]]":
            if cur is not None:
                apps.append(cur)
            cur = {}
            continue
        if cur is None or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip()
        if v in ("true", "false"):
            cur[k] = v == "true"
        elif v.startswith("[") and v.endswith("]"):
            inner = v[1:-1].strip()
            items = []
            if inner:
                for part in inner.split(","):
                    part = part.strip()
                    if len(part) >= 2 and part[0] == '"' and part[-1] == '"':
                        items.append(part[1:-1])
            cur[k] = items
        elif len(v) >= 2 and v[0] == '"' and v[-1] == '"':
            cur[k] = v[1:-1]
        else:
            cur[k] = v
    if cur is not None:
        apps.append(cur)
    return {"apps": apps}


with open(apps_toml, "rb") as f:
    raw_bytes = f.read()
if tomllib is not None:
    cfg = tomllib.loads(raw_bytes.decode("utf-8"))
else:
    cfg = parse_simple_toml(raw_bytes.decode("utf-8"))

manifest_apps = []
skipped = []

for app in cfg.get("apps", []):
    aid = app["id"]
    name = app["name"]
    category = app["category"]
    summary = app["summary"]
    bins = list(app.get("bins", []))
    optional = set(app.get("optional_bins", []))
    launch_bin = app.get("launch_bin", bins[0] if bins else "")
    bundled = bool(app.get("bundled_in_os", False))
    happ = {"happ": app["happ"]} if app.get("happ") else {}

    present_bins = []
    missing_req = []
    for b in bins:
        p = os.path.join(bin_dir, b)
        if os.path.isfile(p) and os.access(p, os.X_OK):
            present_bins.append((b, p))
        elif b not in optional:
            missing_req.append(b)

    if missing_req:
        msg = f"SKIP {aid}: missing required binaries in {bin_dir}: {', '.join(missing_req)}"
        if strict:
            raise SystemExit(f"ERROR: {msg}")
        print(f"WARN: {msg}", file=sys.stderr)
        skipped.append(aid)
        continue

    present_names = [b for b, _ in present_bins]
    if launch_bin not in present_names and present_names:
        launch_bin = present_names[0]

    app_stage = os.path.join(stage_apps, aid)
    app_bin_dir = os.path.join(app_stage, "bin")
    os.makedirs(app_bin_dir, exist_ok=True)

    for b, src in present_bins:
        dst = os.path.join(app_bin_dir, b)
        shutil.copy2(src, dst)
        os.chmod(dst, 0o755)
        if platform_key == "linux_x86_64":
            if shutil.which("patchelf"):
                subprocess.run(
                    ["patchelf", "--set-rpath", "$ORIGIN/../lib:/usr/local/lib", dst],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
        elif platform_key == "macos_arm64":
            if shutil.which("install_name_tool"):
                subprocess.run(
                    ["install_name_tool", "-add_rpath", "@executable_path/../Frameworks", dst],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
            sign_id = os.environ.get("APPLE_SIGN_IDENTITY", "")
            if shutil.which("codesign"):
                if sign_id:
                    subprocess.run(
                        ["codesign", "--force", "--options", "runtime", "--timestamp", "--sign", sign_id, dst],
                        check=True,
                    )
                else:
                    subprocess.run(["codesign", "--force", "--sign", "-", dst], check=False)

    shutil.copy2(license_path, os.path.join(app_stage, "LICENSE"))
    os.chmod(os.path.join(app_stage, "LICENSE"), 0o644)

    app_meta = {
        "id": aid,
        "name": name,
        "category": category,
        "summary": summary,
        "version": version,
        "bins": present_names,
        "launch_bin": launch_bin,
        **happ,
        "bundled_in_os": bundled,
        "platform": platform_key,
    }
    with open(os.path.join(app_stage, "app.json"), "w", encoding="utf-8") as f:
        json.dump(app_meta, f, indent=2)
        f.write("\n")

    tar_members = ["bin", "LICENSE", "app.json"]
    if platform_key == "linux_x86_64":
        gen_script = os.path.join(os.path.dirname(apps_toml), "scripts", "generate_app_icons.py")
        svg_dir = os.path.join(app_stage, "share", "icons", "hicolor", "scalable", "apps")
        desk_dir = os.path.join(app_stage, "share", "applications")
        subprocess.run(
            [
                sys.executable,
                gen_script,
                "--app-id",
                aid,
                "--svg-dir",
                svg_dir,
                "--desktop-dir",
                desk_dir,
            ],
            check=True,
        )
        if os.path.isdir(os.path.join(app_stage, "share")) and os.listdir(os.path.join(app_stage, "share")):
            tar_members.append("share")

    asset = f"app-{aid}-{version}-{platform_dash}.tar.gz"
    tar_path = os.path.join(dist_dir, asset)
    subprocess.run(
        ["tar", "-C", app_stage, "-czf", tar_path, *tar_members],
        check=True,
    )
    h = hashlib.sha256()
    with open(tar_path, "rb") as tf:
        while True:
            chunk = tf.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    digest = h.hexdigest()
    size_bytes = os.path.getsize(tar_path)
    url = f"{base_url.rstrip('/')}/{asset}"
    print(f"PACKED {asset} ({size_bytes} bytes, sha256={digest[:12]}...)")

    manifest_apps.append(
        {
            "id": aid,
            "name": name,
            "category": category,
            "summary": summary,
            "version": version,
            "bins": present_names,
            "launch_bin": launch_bin,
            **happ,
            "bundled_in_os": bundled,
            "platforms": {
                platform_key: {
                    "asset": asset,
                    "url": url,
                    "sha256": digest,
                    "size_bytes": size_bytes,
                }
            },
        }
    )

manifest = {
    "schema_version": 1,
    "release_version": version,
    "base_url": base_url,
    "apps": manifest_apps,
}

out_manifest = (
    os.path.join(dist_dir, "apps-manifest.json")
    if platform_key == "linux_x86_64"
    else os.path.join(dist_dir, "apps-manifest-macos-arm64.json")
)
with open(out_manifest, "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2)
    f.write("\n")
if platform_key == "linux_x86_64":
    plat_manifest = os.path.join(dist_dir, "apps-manifest-linux-x86_64.json")
    with open(plat_manifest, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
print(f"WROTE {out_manifest} ({len(manifest_apps)} apps, skipped={len(skipped)})")
PY

rm -rf "$STAGE_APPS"

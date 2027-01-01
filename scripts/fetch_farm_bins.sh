#!/usr/bin/env bash
# Fetch and verify Linux (x86_64) and macOS (arm64) binaries from https://builds.twin.tf/ (Apache-2.0).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FARM_URL="${FARM_URL:-https://builds.twin.tf}"
FARM_BRANCH="${FARM_BRANCH:-development}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/target/farm-bins}"
APPS_TOML="${APPS_TOML:-$ROOT_DIR/apps.toml}"
FORCE_FETCH="${FORCE_FETCH:-0}"

PLATFORMS=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --force|-f)
      FORCE_FETCH=1
      ;;
    -h|--help)
      cat <<'EOF'
Usage: fetch_farm_bins.sh [--force] [linux-x86_64] [macos-arm64]

Env vars:
  FARM_URL     Build farm base URL (default: https://builds.twin.tf)
  FARM_BRANCH  Branch on build farm (default: development)
  OUT_DIR      Destination directory (default: target/farm-bins)
  APPS_TOML    Catalog manifest (default: apps.toml)
  FORCE_FETCH  Set to 1 to re-download even if SHA256 already matches
EOF
      exit 0
      ;;
    linux-x86_64|macos-arm64)
      PLATFORMS+=("$1")
      ;;
    *)
      echo "ERROR: unsupported argument or platform '$1' (expected linux-x86_64 or macos-arm64)" >&2
      exit 1
      ;;
  esac
  shift
done

if [ "${#PLATFORMS[@]}" -eq 0 ]; then
  PLATFORMS=(linux-x86_64 macos-arm64)
fi

for need in curl zstd file python3; do
  command -v "$need" >/dev/null 2>&1 || { echo "ERROR: required tool '$need' not found in PATH" >&2; exit 1; }
done

fetch_one_platform() {
  local plat="$1"
  local plat_dir="$OUT_DIR/$plat"
  local base_url="${FARM_URL%/}/latest/${FARM_BRANCH}/${plat}"
  mkdir -p "$plat_dir"

  echo "==> Fetching metadata for $plat from $base_url"
  curl -fsSL --proto "=https" --max-redirs 5 --connect-timeout 15 --max-time 60 \
    -o "$plat_dir/SHA256SUMS.part" "$base_url/SHA256SUMS"
  mv -f "$plat_dir/SHA256SUMS.part" "$plat_dir/SHA256SUMS"

  curl -fsSL --proto "=https" --max-redirs 5 --connect-timeout 15 --max-time 60 \
    -o "$plat_dir/VERSIONS.part" "$base_url/VERSIONS"
  mv -f "$plat_dir/VERSIONS.part" "$plat_dir/VERSIONS"

  python3 - "$APPS_TOML" "$plat" "$plat_dir" "$base_url" "$FORCE_FETCH" <<'PY'
import hashlib
import os
import struct
import subprocess
import sys
import tomllib

apps_toml, plat, plat_dir, base_url, force_str = sys.argv[1:6]
force = force_str == "1"

with open(apps_toml, "rb") as f:
    cfg = tomllib.load(f)

ordered_bins = ["hnav"]
seen = {"hnav"}
optional_bins = set()
for app in cfg.get("apps", []):
    opt = set(app.get("optional_bins", []))
    for b in app.get("bins", []):
        if b not in seen:
            ordered_bins.append(b)
            seen.add(b)
        if b in opt:
            optional_bins.add(b)
        else:
            optional_bins.discard(b)

sums = {}
with open(os.path.join(plat_dir, "SHA256SUMS"), "r", encoding="utf-8") as f:
    for line in f:
        parts = line.strip().split()
        if len(parts) >= 2:
            sums[parts[1].lstrip("*")] = parts[0]

versions = {}
with open(os.path.join(plat_dir, "VERSIONS"), "r", encoding="utf-8") as f:
    for line in f:
        parts = line.strip().split()
        if len(parts) >= 3:
            versions[parts[0]] = (parts[1], parts[2])


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def check_macho_arm64(path):
    with open(path, "rb") as fh:
        data = fh.read()
    if len(data) < 32:
        raise RuntimeError(f"{path}: truncated Mach-O header")
    magic, cputype, _cpusub, _filetype, ncmds, sizeofcmds, _flags, _res = struct.unpack_from("<IIIIIIII", data, 0)
    if magic != 0xFEEDFACF:
        raise RuntimeError(f"{path}: expected Mach-O 64-bit magic 0xfeedfacf, got 0x{magic:08x}")
    if cputype != 0x0100000C:
        raise RuntimeError(f"{path}: expected CPU_TYPE_ARM64 (0x0100000c), got 0x{cputype:08x}")
    offset = 32
    end_cmds = 32 + sizeofcmds
    if end_cmds > len(data):
        raise RuntimeError(f"{path}: Mach-O load commands exceed file size")
    has_code_sig = False
    dylib_cmds = {0xC, 0x80000018, 0x8000001F, 0x20, 0x80000023}
    for _ in range(ncmds):
        if offset + 8 > end_cmds:
            raise RuntimeError(f"{path}: truncated Mach-O load command")
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmdsize < 8 or offset + cmdsize > end_cmds:
            raise RuntimeError(f"{path}: invalid Mach-O load command size {cmdsize}")
        if cmd == 0x1D:
            has_code_sig = True
        elif cmd in dylib_cmds:
            name_off = struct.unpack_from("<I", data, offset + 8)[0]
            if name_off >= cmdsize:
                raise RuntimeError(f"{path}: invalid dylib name offset {name_off}")
            raw_name = data[offset + name_off : offset + cmdsize].split(b"\x00", 1)[0]
            dylib_path = raw_name.decode("utf-8", errors="replace")
            if not (dylib_path.startswith("/System/Library/") or dylib_path.startswith("/usr/lib/")):
                raise RuntimeError(f"{path}: non-system LC_LOAD_DYLIB: {dylib_path}")
        offset += cmdsize
    if not has_code_sig:
        raise RuntimeError(f"{path}: missing LC_CODE_SIGNATURE (0x1D)")


def sanity_check(path, plat_name):
    desc = subprocess.check_output(["file", "-b", path], text=True).strip()
    if plat_name == "linux-x86_64":
        if "ELF 64-bit" not in desc or ("x86-64" not in desc and "x86_64" not in desc):
            raise RuntimeError(f"{path}: unexpected file type for linux-x86_64: {desc}")
    elif plat_name == "macos-arm64":
        if "Mach-O 64-bit" not in desc or "arm64" not in desc:
            raise RuntimeError(f"{path}: unexpected file type for macos-arm64: {desc}")
        check_macho_arm64(path)


manifest_rows = []
for b in ordered_bins:
    expected = sums.get(b)
    if not expected:
        if b in optional_bins:
            print(f"WARN: optional binary {b} absent from {plat}/SHA256SUMS", file=sys.stderr)
            continue
        raise SystemExit(f"ERROR: required binary '{b}' missing from {plat}/SHA256SUMS")

    dst = os.path.join(plat_dir, b)
    if not force and os.path.isfile(dst) and os.access(dst, os.X_OK) and sha256_file(dst) == expected:
        status = "cached"
    else:
        part = dst + ".part"
        zst_part = dst + ".zst.part"
        for p in (part, zst_part):
            if os.path.exists(p):
                os.remove(p)

        dl_ok = subprocess.run(
            ["curl", "-fsSL", "--proto", "=https", "--max-redirs", "5", "--connect-timeout", "15", "--max-time", "300", "-o", zst_part, f"{base_url}/{b}.zst"],
            stderr=subprocess.DEVNULL,
            check=False,
        ).returncode == 0
        if dl_ok:
            with open(part, "wb") as out_fh:
                subprocess.run(["zstd", "-dc", zst_part], stdout=out_fh, check=True)
            os.remove(zst_part)
        else:
            if os.path.exists(zst_part):
                os.remove(zst_part)
            subprocess.run(
                ["curl", "-fsSL", "--proto", "=https", "--max-redirs", "5", "--connect-timeout", "15", "--max-time", "300", "-o", part, f"{base_url}/{b}"],
                check=True,
            )

        actual = sha256_file(part)
        if actual != expected:
            os.remove(part)
            raise SystemExit(f"ERROR: SHA256 mismatch for {plat}/{b} (expected {expected}, got {actual})")
        os.chmod(part, 0o755)
        os.replace(part, dst)
        status = "fetched"

    sanity_check(dst, plat)
    repo, sha = versions.get(b, ("unknown", "unknown"))
    manifest_rows.append((b, repo, sha, expected[:12], os.path.getsize(dst), status))

print(f"\nManifest for {plat} ({len(manifest_rows)} binaries):")
print(f"{'BINARY':<16} {'REPO':<32} {'COMMIT':<40} {'SHA256':<12} {'SIZE':>10}  STATUS")
for b, repo, sha, short_sum, sz, status in manifest_rows:
    print(f"{b:<16} {repo:<32} {sha:<40} {short_sum:<12} {sz:>10}  {status}")
PY
}

for p in "${PLATFORMS[@]}"; do
  fetch_one_platform "$p"
done

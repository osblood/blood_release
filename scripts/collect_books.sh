#!/usr/bin/env bash
# Collect native pure-Blood Markdown manuals (.collection_docs) and their OSchema/flow macro
# sources from sibling Blood OS repos into a lean directory (<= 15 MB) for offline reading
# in Blood Navigator Books (hbooks / docs_view).
set -euo pipefail

DEST_DIR="${1:-}"
if [ -z "$DEST_DIR" ]; then
  echo "Usage: $0 <dest-books-dir> [code-dir]" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CODE_DIR="${2:-${HERO_BOOKS_CODE_DIR:-$(cd "$SCRIPT_DIR/../.." && pwd)}}"
MAX_PNG_BYTES="${HERO_BOOKS_MAX_PNG_BYTES:-140000}"
MAX_TOTAL_BYTES="${HERO_BOOKS_MAX_TOTAL_BYTES:-15728640}"

REPOS=(
  blood_home
  blood_navigator
  blood_office
  blood_business
  blood_planner
  blood_communicator
  blood_videoconf
  blood_voice
  blood_whiteboard
  blood_code
  blood_photo
  blood_vector
  blood_cad
  blood_film
  blood_music
  blood_video_director
  blood_foundry
  blood_lab
  blood_proc
  blood_db
  blood_indexer
  blood_embedder
  www_blood_os
)

rm -rf "$DEST_DIR"
mkdir -p "$DEST_DIR"

python3 - "$CODE_DIR" "$DEST_DIR" "$MAX_PNG_BYTES" "$MAX_TOTAL_BYTES" "${REPOS[@]}" <<'PY'
import os
import shutil
import sys

code_dir = sys.argv[1]
dest_dir = sys.argv[2]
max_png_bytes = int(sys.argv[3])
max_total_bytes = int(sys.argv[4])
repos = sys.argv[5:]

SKIP_DIRS = {"target", "build", "dist", "out", "node_modules", ".git", "coverage", "vendor"}
ALLOW_DOC_EXT = {".md", ".toml", ".svg", ".png"}
ALLOW_MACRO_EXT = {".oschema", ".otoml", ".toml", ".hflow", ".md", ".svg"}

copied_books = 0
total_bytes = 0
large_pngs = []


def copy_tree_filtered(src_root, dst_root, allow_exts):
    global total_bytes
    if not os.path.isdir(src_root):
        return
    for root, dirs, files in os.walk(src_root):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS)
        for fname in sorted(files):
            if fname.startswith("."):
                continue
            ext = os.path.splitext(fname)[1].lower()
            if ext not in allow_exts:
                continue
            src_file = os.path.join(root, fname)
            sz = os.path.getsize(src_file)
            rel = os.path.relpath(src_file, src_root)
            dst_file = os.path.join(dst_root, rel)
            os.makedirs(os.path.dirname(dst_file), exist_ok=True)
            shutil.copy2(src_file, dst_file)
            total_bytes += sz


for repo in repos:
    repo_src = os.path.join(code_dir, repo)
    docs_src = os.path.join(repo_src, "docs")
    marker = os.path.join(docs_src, ".collection_docs")
    if not os.path.isfile(marker):
        continue
    repo_dest = os.path.join(dest_dir, repo)
    docs_dest = os.path.join(repo_dest, "docs")
    os.makedirs(docs_dest, exist_ok=True)
    shutil.copy2(marker, os.path.join(docs_dest, ".collection_docs"))
    total_bytes += os.path.getsize(marker)

    repo_books = 0
    for entry in sorted(os.listdir(docs_src)):
        if entry.startswith(".") or entry in SKIP_DIRS or entry == "research":
            continue
        book_src = os.path.join(docs_src, entry)
        if not os.path.isdir(book_src):
            continue
        if os.path.exists(os.path.join(book_src, ".collection_docs")):
            continue
        book_dest = os.path.join(docs_dest, entry)
        has_md = False
        for root, dirs, files in os.walk(book_src):
            dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS)
            for fname in sorted(files):
                if fname.startswith("."):
                    continue
                ext = os.path.splitext(fname)[1].lower()
                if ext not in ALLOW_DOC_EXT:
                    continue
                src_file = os.path.join(root, fname)
                sz = os.path.getsize(src_file)
                if ext == ".png" and sz > max_png_bytes:
                    large_pngs.append((sz, os.path.relpath(src_file, code_dir)))
                    continue
                rel = os.path.relpath(src_file, book_src)
                dst_file = os.path.join(book_dest, rel)
                os.makedirs(os.path.dirname(dst_file), exist_ok=True)
                shutil.copy2(src_file, dst_file)
                total_bytes += sz
                if ext == ".md":
                    has_md = True
        if has_md:
            copied_books += 1
            repo_books += 1
        elif os.path.isdir(book_dest):
            shutil.rmtree(book_dest, ignore_errors=True)

    # Copy lightweight oschemas/ and hflow_tests/ referenced by !!oschemas / !!flows macros
    if repo_books > 0:
        svc_root = os.path.join(repo_src, "services")
        if os.path.isdir(svc_root):
            for svc in sorted(os.listdir(svc_root)):
                osch = os.path.join(svc_root, svc, "oschemas")
                if os.path.isdir(osch):
                    copy_tree_filtered(osch, os.path.join(repo_dest, "services", svc, "oschemas"), ALLOW_MACRO_EXT)
        hflow_src = os.path.join(repo_src, "hflow_tests", "groups_boxes")
        if os.path.isdir(hflow_src):
            copy_tree_filtered(hflow_src, os.path.join(repo_dest, "hflow_tests", "groups_boxes"), ALLOW_MACRO_EXT)

if total_bytes > max_total_bytes:
    # Trim largest PNGs first if ever over budget while preserving all Markdown/TOML/SVG/OSchema
    pngs = []
    for root, _, files in os.walk(dest_dir):
        for fname in files:
            if fname.lower().endswith(".png"):
                p = os.path.join(root, fname)
                pngs.append((os.path.getsize(p), p))
    pngs.sort(reverse=True)
    for sz, p in pngs:
        if total_bytes <= max_total_bytes:
            break
        os.remove(p)
        total_bytes -= sz

mb = total_bytes / (1024.0 * 1024.0)
print(f"collect_books: {copied_books} manuals packed into {dest_dir} ({mb:.2f} MB, skipped_large_pngs={len(large_pngs)})")
if copied_books == 0:
    print("WARN: collect_books found 0 manuals in", code_dir, file=sys.stderr)
if total_bytes > max_total_bytes:
    raise SystemExit(f"ERROR: bundled books exceed budget ({total_bytes} > {max_total_bytes})")
PY

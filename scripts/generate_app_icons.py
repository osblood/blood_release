#!/usr/bin/env python3
"""Generate branded Hero Blood SVG icons and NoDisplay=true .desktop files (Apache-2.0)."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class GuiAppSpec:
    app_id: str
    slug: str
    command: str  # a program, or for an app that is a happ: hnav --app SERVICE/HAPP
    display_name: str
    badge_label: str
    wayland_app_id: str
    categories: str


GUI_APPS: tuple[GuiAppSpec, ...] = (
    GuiAppSpec("office", "office", "hoffice", "Blood Office", "OFFICE", "bloodoffice", "Office;WordProcessor;Spreadsheet;Presentation;"),
    GuiAppSpec("business", "business", "hnav --app blood_business/business", "Blood Business", "BIZ", "business", "Office;Finance;"),
    GuiAppSpec("planner", "planner", "hnav --app hero_planner/planner", "Blood Planner", "PLAN", "planner", "Office;ProjectManagement;"),
    GuiAppSpec("foundry", "foundry", "hnav --app blood_foundry/foundry", "Blood Foundry", "FOUNDRY", "foundry", "Development;RevisionControl;"),
    GuiAppSpec("communicator", "chat", "hchat", "Blood Chat", "CHAT", "chat", "Network;Chat;InstantMessaging;"),
    GuiAppSpec("mail", "mail", "hmail", "Blood Mail", "MAIL", "mail", "Network;Email;Office;"),
    GuiAppSpec("calendar", "cal", "hcal", "Blood Calendar", "CAL", "calendar", "Office;Calendar;"),
    GuiAppSpec("contacts", "contacts", "hcontacts", "Blood Contacts", "CONTACTS", "contacts", "Office;ContactManagement;"),
    GuiAppSpec("meet", "meet", "hmeet", "Blood Meet", "MEET", "blood-videoconf", "Network;VideoConference;AudioVideo;"),
    GuiAppSpec("lab", "lab", "hnav --app blood_lab/lab", "Blood Lab", "LAB", "blood-lab", "Development;Utility;"),
    GuiAppSpec("photo", "photo", "hphoto_ui", "Blood Photo", "PHOTO", "blood-photo", "Graphics;Photography;RasterGraphics;"),
    GuiAppSpec("vector", "vector", "hvector_ui", "Blood Vector", "VECTOR", "blood-vector", "Graphics;VectorGraphics;"),
    GuiAppSpec("cad", "cad", "hcad_ui", "Blood CAD", "CAD", "blood-cad", "Graphics;Engineering;3DGraphics;"),
    GuiAppSpec("film", "film", "hfilm_ui", "Blood Film", "FILM", "blood-film", "AudioVideo;Video;AudioVideoEditing;"),
    GuiAppSpec("music", "music", "hmusic_ui", "Blood Music", "MUSIC", "blood-music", "AudioVideo;Audio;Music;"),
    GuiAppSpec("video_director", "video", "hvideo_ui", "Blood Video Director", "VIDEO", "blood-video-director", "AudioVideo;Video;AudioVideoEditing;"),
    GuiAppSpec("whiteboard", "whiteboard", "hboard_ui", "Blood Whiteboard", "BOARD", "whiteboard", "Graphics;Office;"),
    GuiAppSpec("code", "code", "hnav --app blood_code/code", "Blood Code", "CODE", "code", "Development;IDE;"),
)

BY_APP_ID = {spec.app_id: spec for spec in GUI_APPS}


def label_metrics(label: str) -> tuple[int, str]:
    n = len(label)
    if n <= 4:
        return 76, "4"
    if n <= 6:
        return 66, "3"
    return 58, "2"


def render_app_svg(spec: GuiAppSpec) -> str:
    font_size, letter_spacing = label_metrics(spec.badge_label)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <defs>
    <radialGradient id="redGlow" cx="50%" cy="40%" r="55%">
      <stop offset="0%" stop-color="#DC2626" stop-opacity="0.22"/>
      <stop offset="100%" stop-color="#DC2626" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="bloodCrimson" x1="136" y1="80" x2="376" y2="320" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#EF4444"/>
      <stop offset="55%" stop-color="#DC2626"/>
      <stop offset="100%" stop-color="#B91C1C"/>
    </linearGradient>
  </defs>

  <!-- Dark obsidian rounded badge with subtle Blood crimson border -->
  <rect x="24" y="24" width="464" height="464" rx="108" fill="#121216" stroke="#DC2626" stroke-opacity="0.65" stroke-width="6"/>
  <rect x="24" y="24" width="464" height="464" rx="108" fill="url(#redGlow)"/>

  <!-- Official 3-bar Hero lowercase h mark in Blood crimson -->
  <g transform="translate(256 192) scale(11.5) translate(-8 -10)" fill="url(#bloodCrimson)">
    <path d="M0 20V2a2 2 0 0 1 2-2h2v20z"/>
    <path d="M6 7h4v7H6z"/>
    <path d="M12 20V7h2a2 2 0 0 1 2 2v11z"/>
  </g>

  <!-- Crisp bold uppercase app badge label -->
  <text x="256" y="410" text-anchor="middle" fill="#F4F4F5" font-family="'DejaVu Sans', 'Ubuntu', 'Liberation Sans', sans-serif" font-size="{font_size}" font-weight="700" letter-spacing="{letter_spacing}">{spec.badge_label}</text>
</svg>
'''


def render_desktop_entry(spec: GuiAppSpec, exec_cmd: str, wm_class: str) -> str:
    return (
        "[Desktop Entry]\n"
        "Version=1.0\n"
        "Type=Application\n"
        f"Name={spec.display_name}\n"
        f"Exec={exec_cmd}\n"
        f"Icon=hero-blood-{spec.slug}\n"
        "Terminal=false\n"
        "NoDisplay=true\n"
        f"Categories={spec.categories}\n"
        "StartupNotify=true\n"
        f"StartupWMClass={wm_class}\n"
    )


def maybe_render_png(svg_path: Path, png_path: Path, size: int = 256) -> bool:
    rsvg = shutil.which("rsvg-convert")
    if rsvg:
        subprocess.run([rsvg, "-w", str(size), "-h", str(size), str(svg_path), "-o", str(png_path)], check=True)
        return True
    return False


def write_outputs(
    specs: list[GuiAppSpec],
    svg_dir: Path,
    png_dir: Path | None,
    desktop_dir: Path | None,
    exec_prefix: str,
    include_wayland_aliases: bool,
    navigator_exec: str = "",
) -> None:
    svg_dir.mkdir(parents=True, exist_ok=True)
    if png_dir is not None:
        png_dir.mkdir(parents=True, exist_ok=True)
    if desktop_dir is not None:
        desktop_dir.mkdir(parents=True, exist_ok=True)
        if include_wayland_aliases and navigator_exec:
            nav_alias = desktop_dir / "blood-navigator.desktop"
            nav_alias.write_text(
                "[Desktop Entry]\n"
                "Version=1.0\n"
                "Type=Application\n"
                "Name=Hero Blood Navigator\n"
                f"Exec={navigator_exec}\n"
                "Icon=hero-blood-navigator\n"
                "Terminal=false\n"
                "NoDisplay=true\n"
                "Categories=Utility;Office;Development;\n"
                "StartupNotify=true\n"
                "StartupWMClass=blood-navigator\n",
                encoding="utf-8",
            )
            os.chmod(nav_alias, 0o644)

    for spec in specs:
        svg_path = svg_dir / f"hero-blood-{spec.slug}.svg"
        svg_path.write_text(render_app_svg(spec), encoding="utf-8")
        os.chmod(svg_path, 0o644)
        if png_dir is not None:
            png_path = png_dir / f"hero-blood-{spec.slug}.png"
            maybe_render_png(svg_path, png_path, 256)
            if png_path.exists():
                os.chmod(png_path, 0o644)
        if desktop_dir is not None:
            exec_cmd = f"{exec_prefix.rstrip('/')}/{spec.command}" if exec_prefix else spec.command
            # The class hnav is the Navigator itself, so a happ goes by the name of its window.
            wm_class = spec.wayland_app_id if " " in spec.command else spec.command
            main_desktop = desktop_dir / f"hero-blood-{spec.slug}.desktop"
            main_desktop.write_text(render_desktop_entry(spec, exec_cmd, wm_class), encoding="utf-8")
            os.chmod(main_desktop, 0o644)
            if include_wayland_aliases and spec.wayland_app_id:
                wl_desktop = desktop_dir / f"{spec.wayland_app_id}.desktop"
                wl_desktop.write_text(render_desktop_entry(spec, exec_cmd, spec.wayland_app_id), encoding="utf-8")
                os.chmod(wl_desktop, 0o644)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate branded Hero Blood app icons and .desktop entries")
    parser.add_argument("--svg-dir", required=True, help="Output directory for hero-blood-<slug>.svg files")
    parser.add_argument("--png-dir", default="", help="Optional output directory for 256x256 PNG icons (if rsvg-convert is available)")
    parser.add_argument("--desktop-dir", default="", help="Optional output directory for NoDisplay=true .desktop files")
    parser.add_argument("--exec-prefix", default="", help="Prefix for Exec= command in .desktop files (e.g. /usr/local/bin)")
    parser.add_argument("--app-id", default="", help="Generate only for a single apps.toml app id (no-op if CLI-only)")
    parser.add_argument("--no-wayland-aliases", action="store_true", help="Do not write <wayland-app-id>.desktop aliases")
    parser.add_argument("--navigator-exec", default="", help="Optional Exec= path to emit NoDisplay=true blood-navigator.desktop Wayland alias")
    args = parser.parse_args()

    if args.app_id:
        spec = BY_APP_ID.get(args.app_id)
        if spec is None:
            return 0
        specs = [spec]
    else:
        specs = list(GUI_APPS)

    write_outputs(
        specs=specs,
        svg_dir=Path(args.svg_dir),
        png_dir=Path(args.png_dir) if args.png_dir else None,
        desktop_dir=Path(args.desktop_dir) if args.desktop_dir else None,
        exec_prefix=args.exec_prefix,
        include_wayland_aliases=not args.no_wayland_aliases,
        navigator_exec=args.navigator_exec if not args.app_id else "",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

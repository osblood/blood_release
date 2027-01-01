# Local Hero in Blood (Standard & Lite Release Packaging)

Run a self-contained local Hero workspace written in [Blood](https://github.com/anomalyco/blood) (`0.0.29`) on Linux (`x86_64`) or macOS (Apple Silicon `arm64` only) with **zero external Hero cloud dependencies**. All cloud AI model calls route through **OpenRouter** (`OPENROUTER_API_KEY`) or an opt-in local OpenAI-compatible server (Ollama, `llama.cpp`, vLLM, LM Studio), pure-Blood **offline voice (STT + TTS)** works out of the box on CPU, and all **Blood OS Manuals** are bundled natively in the **Books** tab.

## Quick 1-Line Install (Linux `x86_64` & macOS Apple Silicon `arm64`)

```bash
curl -fsSL https://raw.githubusercontent.com/osblood/blood_release/development/get.sh | sh
```

Optional environment flags: `BLOOD_VARIANT=lite`, `BLOOD_VERSION=v0.1.20`, `BLOOD_PORTABLE=1` (extracts Linux tarball to `~/.local/opt/hero-blood` without `sudo`).

## Release Variants (`0.1.20`)

| Variant | Linux Package | macOS Package (Apple Silicon) | Size (approx.) | Offline Voice |
|---|---|---|---|---|
| **Standard (Default)** | `hero-blood_0.1.20_amd64.deb` / `hero-blood-0.1.20-linux-x86_64.tar.gz` | `Hero-Blood-0.1.20-macos-arm64.dmg` (`.zip` / `.tar.gz`) | ~155-180 MB | Offline STT (`hvoice`, `tinyasr`) + Offline TTS (`htts`, Gradium Phonon 31M Apache-2.0) pre-bundled |
| **Lite** | `hero-blood-lite_0.1.20_amd64.deb` / `hero-blood-lite-0.1.20-linux-x86_64.tar.gz` | `Hero-Blood-Lite-0.1.20-macos-arm64.dmg` (`.zip` / `.tar.gz`) | ~65-90 MB | Includes `hvoice` and `htts` engines without bundled weights; uses OpenRouter cloud voice or 1-click offline download in `Settings -> Voice` |

Both variants default to `STT_ENGINE=auto` and `TTS_ENGINE=auto` in `~/.config/hero-blood/openrouter.env`: Standard silently uses offline local CPU voice with zero cloud calls, while Lite silently uses OpenRouter cloud voice until you click download in `Settings -> Voice`.

## What Is Included

| Binary | Role |
|---|---|
| `hnav` | Hero Navigator native GPU desktop shell |
| `hoffice` | Native Office suite with lossless directory-based `.hflow` export/import |
| `hbiz` | Blood Business CRM, deals, contracts, books, people, and invoices (service and CLI). Its window: `hnav --app blood_business/business` |
| `hfoundry` | Local SQLite-backed Hero Foundry repository server and CLI. Its window: `hnav --app blood_foundry/foundry` |
| `hplanner` | Projects, boards, plans, and `.hflow` export/import (service and CLI). Its window: `hnav --app hero_planner/planner` |
| `hcommunicator`, `hchat` | Local-first communicator service and chat UI over binary RPC |
| `hmail` | Threaded Gmail-style mail between Heroes and connected Gmail accounts |
| `hcal` | Local-first week and month calendar with Hero invitations and booking slots |
| `hcontacts` | Private address book, contact groups, and Hero trust permissions |
| `hmeet` | End-to-end encrypted video conferencing over Mycelium with local recording and offline transcripts |
| `hlab` | Local workstation and service CLI. Its window: `hnav --app blood_lab/lab` |
| `hproc` | Process manager and service runner in Blood |
| `hvoice` | Pure-Blood offline speech-to-text (`tinyasr` + Silero VAD + ALSA/AudioToolbox mic capture) |
| `htts` | Pure-Blood offline text-to-speech (Gradium Phonon 31M Q8_0 Apache-2.0, 24 kHz WAV) |
| `heroblood`, `bloodos`, `hero-blood-launch` | Zero-terminal desktop launcher (loads OpenRouter env, discovers bundled voice models, starts local services, launches `hnav`) |

## Zero-Terminal Desktop Install (Linux `x86_64`)

### Option A: Debian / Ubuntu `.deb` Package

Standard (recommended, offline STT + TTS included out of the box):

```bash
sudo apt install ./hero-blood_0.1.20_amd64.deb
```

Lite (smaller download, cloud voice or 1-click offline download in Settings):

```bash
sudo apt install ./hero-blood-lite_0.1.20_amd64.deb
```

Then launch **Hero Blood Navigator** from your desktop application menu, or run `heroblood` (or `bloodos` or `hero-blood-launch`).
On first launch, the **Welcome to Blood OS** startup popup lets you paste and save your OpenRouter API key right away (stored locally with `chmod 600` in `~/.config/hero-blood/openrouter.env`), or click **Switch to Local AI** to configure a local OpenAI-compatible server. The default AI model is Qwen 4 (`qwen/qwen4-35b-a3b`), and you can switch provider or model anytime in `Settings` -> `AI Provider`.

In `Settings` -> `Voice`:
- **Voice input** (`STT_ENGINE`): `Auto (Local first)` / `Local only` / `Cloud (OpenRouter)`
- **Read aloud** (`TTS_ENGINE`): `Auto (Local first)` / `Local only` / `Cloud (OpenRouter)`
- On Lite installs, click **Download Offline Voice (~105 MB)** to fetch `en-es-it-pt.tzf.gz`, `silero_vad.onnx.gz`, `tinylid.bin.gz`, `tinypar.tpar.gz`, and `phonon-31m-en` into `~/hero/var/voice/`.

### Option B: Portable `.tar.gz` Archive

```bash
tar -xzf hero-blood-0.1.20-linux-x86_64.tar.gz
cd hero-blood-0.1.20-linux-x86_64
./heroblood
```

## App Store & Per-App CLI Installer (`heroblood`)

The base OS packages keep only the core binaries plus bundled offline Blood OS Manuals. All 23 catalog apps across Core (`office`, `business`, `planner`, `foundry`, `communicator`, `mail`, `calendar`, `contacts`, `meet`, `proc`, `lab`, `voice`, `code`), Creative (`photo`, `vector`, `cad`, `film`, `music`, `video_director`, `whiteboard`), and Infrastructure (`db`, `embedder`, `indexer`) are indexed in `apps-manifest.json` as SHA256-verified per-app tarballs (`app-<id>-0.1.20-<platform>.tar.gz`).

- **GUI:** Open **Marketplace** in Blood Navigator (`hnav`) to filter by category, multi-select apps, or click **Install All** / **Install** / **Update** / **Uninstall**.
- **CLI:**
  ```bash
  heroblood list-apps
  heroblood install photo whiteboard code
  heroblood install --all
  heroblood uninstall photo
  ```

## macOS (Apple Silicon)

Requires Apple Silicon (`arm64`) on macOS 15 or newer (built natively on Apple Metal with zero external runtime dependencies).

- **Standard (recommended, ~155 MB, offline STT + TTS included):** `Hero-Blood-0.1.20-macos-arm64.dmg`
- **Lite (~65 MB, cloud voice or 1-click offline download in `Settings -> Voice`):** `Hero-Blood-Lite-0.1.20-macos-arm64.dmg`

1. Open `Hero-Blood-0.1.20-macos-arm64.dmg` (or the Lite `.dmg`) and drag `Hero Blood.app` into **Applications**.
2. Because Apple Developer ID signing and notarization are not yet enabled on these builds, macOS Gatekeeper will ask once on first launch. Use either of these one-time steps:
   - **Finder:** **Right-click `Hero Blood.app` -> Open**, then click **Open** in the confirmation dialog.
   - **Terminal:** clear the quarantine attribute after copying to Applications:
     ```bash
     xattr -cr "/Applications/Hero Blood.app"
     ```
     (For Lite, replace `Hero Blood.app` with `Hero Blood Lite.app`.)

## Build Packages & Verify

Build both Standard and Lite `.deb` and `.tar.gz` packages and run the end-to-end verification suite:

```bash
make package-linux
make package-apps
make sha256sums
make test-e2e
make check-macos-packager
```

## macOS Build & `.app` / `.dmg` Package (Apple Silicon `arm64` only)

On an Apple Silicon Mac, build all binaries from source and package `Hero-Blood-0.1.20-macos-arm64.{dmg,zip,tar.gz}` (Standard) and `Hero-Blood-Lite-0.1.20-macos-arm64.{dmg,zip,tar.gz}` (Lite):

```bash
bash scripts/install.sh && make -C ~/hero/code/blood_voice models models-tts && make package-macos
```

## Build from Source (Linux & macOS)

1. Install Blood `0.0.29`, build all binaries from Forge sources, and install binaries to `~/hero/bin`:

```bash
bash scripts/install.sh
```

2. Optionally download offline STT + TTS weights into `~/hero/var/voice`:

```bash
make -C ~/hero/code/blood_voice models models-tts
```

3. Configure your OpenRouter API key (or a local OpenAI-compatible endpoint) either directly inside Hero Navigator (`hnav` -> `Settings` -> `AI Provider`) or via the env template:

```bash
mkdir -p ~/.config/hero-blood
cp openrouter.env.example ~/.config/hero-blood/openrouter.env
chmod 600 ~/.config/hero-blood/openrouter.env
```

4. Start the local services and launch Hero Navigator:

```bash
bash scripts/run.sh
```

To stop local services cleanly:

```bash
bash scripts/run.sh --stop
```

## License

Licensed under the Apache License, Version 2.0 (`Apache-2.0`; see `LICENSE` and `NOTICE`).

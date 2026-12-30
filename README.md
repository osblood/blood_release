# Minimal Local Hero in Blood (OpenRouter-Only Release Packaging)

Run a self-contained local Hero workspace written in [Blood](https://github.com/anomalyco/blood) (`0.0.28`) on Linux (`x86_64`) or macOS (Apple Silicon `arm64` only) with **zero external Hero cloud dependencies**. All cloud AI model calls route exclusively through **OpenRouter** (`OPENROUTER_API_KEY`), with an optional offline CPU Speech-to-Text (`blood_voice` / `hvoice`) mode in Hero Navigator.

## What Is Included

| Binary | Role |
|---|---|
| `hnav` | Hero Navigator native GPU desktop shell |
| `hoffice` | Native Office suite with lossless directory-based `.hflow` export/import |
| `hfoundry`, `hfoundry_ui` | Local SQLite-backed Hero Foundry repository server and UI |
| `hplanner`, `hplanner_ui` | Projects, boards, plans, and `.hflow` export/import |
| `hcommunicator`, `hchat` | Local-first communicator service and chat UI over binary RPC |
| `hlab`, `hlab_ui` | Local workstation and service CLI + desktop UI |
| `hero-blood-launch` | Zero-terminal desktop launcher (loads OpenRouter env if present, starts local services, launches `hnav`) |

## Zero-Terminal Desktop Install (Linux `x86_64`)

### Option A: Debian / Ubuntu `.deb` Package

```bash
sudo apt install ./hero-blood-minimal_0.1.4_amd64.deb
```

(Or `sudo dpkg -i hero-blood-minimal_0.1.4_amd64.deb && sudo apt-get install -f`.)

Then launch **Hero Blood Navigator** from your desktop application menu, or run `hero-blood-launch`.
On first launch, the **Welcome to Blood OS** startup popup lets you paste and save your OpenRouter API key right away (stored locally with `chmod 600` in `~/.config/hero-blood/openrouter.env`), or click **Switch to Local AI** to configure a local OpenAI-compatible server (Ollama `http://localhost:11434/v1`, `llama.cpp`, vLLM, or LM Studio). The default AI model is Qwen 4 (`qwen/qwen4-35b-a3b`), and you can switch provider or model anytime in `Settings` -> `AI Provider`.

In `Settings` -> `Voice input`, you can choose between `Auto` (uses local `blood_voice` `hvoice` on CPU when installed and falls back to OpenRouter cloud voice), `Local (blood_voice CPU)`, or `Cloud (OpenRouter)`. Read aloud (TTS) and Talk Mode work with both voice input engines. Browser-style app tabs (`Open apps in tabs`, ON by default in `Settings`) host apps inside `hnav` alongside a continuous docked Ask AI drawer.

### Option B: Portable `.tar.gz` Archive

```bash
tar -xzf hero-blood-minimal-0.1.4-linux-x86_64.tar.gz
cd hero-blood-minimal-0.1.4-linux-x86_64
./hero-blood-launch
```

## Build Packages & Verify

Build the `.deb`, `.tar.gz`, and run the end-to-end verification suite:

```bash
make package-deb
make package-tarball
make test-e2e
make check-macos-packager
```

## macOS Build & `.app` Package (Apple Silicon `arm64` only)

On an Apple Silicon Mac, build all binaries from Forge sources and package `dist/Hero-Blood-Minimal-0.1.4-macos-arm64.zip` (and `.tar.gz`) containing `Hero Blood Minimal.app` in one command:

```bash
bash scripts/install.sh && make package-macos
```

## Optional Local CPU Voice STT (`blood_voice` / `hvoice`)

`blood_voice` provides offline CPU speech-to-text (`hvoice`) without sending audio to the cloud. (Note: `blood_voice` currently requires macOS for building `hvoice` due to `AudioToolbox` microphone bindings; on Linux, `hnav` automatically falls back to OpenRouter STT under `STT_ENGINE=auto`.)

When `hvoice` is built and installed in `~/hero/bin`, download its ~77 MB `tinyasr` model weights into `~/hero/var/voice` in one command:

```bash
make -C ~/hero/code/blood_voice models
```

## Build from Source (Linux & macOS)

1. Install Blood `0.0.28`, build the minimal local bundle from Forge sources, and install binaries to `~/hero/bin`:

```bash
bash scripts/install.sh
```

2. Configure your OpenRouter API key (or a local OpenAI-compatible endpoint) either directly inside Hero Navigator (`hnav` -> `Settings` -> `AI Provider`) or via the env template:

```bash
mkdir -p ~/.config/hero-blood
cp openrouter.env.example ~/.config/hero-blood/openrouter.env
chmod 600 ~/.config/hero-blood/openrouter.env
# Edit ~/.config/hero-blood/openrouter.env and set OPENROUTER_API_KEY
```

3. Start the minimal local services and launch Hero Navigator:

```bash
bash scripts/run.sh
```

To stop local services cleanly:

```bash
bash scripts/run.sh --stop
```

## License

Licensed under the Apache License, Version 2.0 (`Apache-2.0`; see `LICENSE` and `NOTICE`).

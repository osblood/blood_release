# Minimal Local Hero in Blood (OpenRouter-Only Release Packaging)

> **Status:** Private staging repository `blood_code/blood_release` on Forge. Held strictly private: public GitHub distribution awaits rights-holder, license, and maintainer approval.

Run a self-contained local Hero workspace written in [Blood](https://github.com/anomalyco/blood) (`0.0.26`) on Linux (`x86_64`) or macOS (Apple Silicon `arm64` only) with **zero external Hero cloud dependencies**. All AI model calls route exclusively through **OpenRouter** (`OPENROUTER_API_KEY`).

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
sudo apt install ./hero-blood-minimal_0.1.1_amd64.deb
```

(Or `sudo dpkg -i hero-blood-minimal_0.1.1_amd64.deb && sudo apt-get install -f`.)

Then launch **Hero Blood Navigator** from your desktop application menu, or run `hero-blood-launch`.
On first launch, the **Welcome to Blood OS** startup popup lets you paste and save your OpenRouter API key right away (stored locally with `chmod 600` in `~/.config/hero-blood/openrouter.env`). The default AI model is Qwen 4 (`qwen/qwen4-35b-a3b`), and you can switch to DeepSeek or any tool-calling model anytime in `Settings` -> `AI Provider (OpenRouter)`.

### Option B: Portable `.tar.gz` Archive

```bash
tar -xzf hero-blood-minimal-0.1.1-linux-x86_64.tar.gz
cd hero-blood-minimal-0.1.1-linux-x86_64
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

On an Apple Silicon Mac, build all binaries from Forge sources and package `dist/Hero-Blood-Minimal-0.1.1-macos-arm64.zip` (and `.tar.gz`) containing `Hero Blood Minimal.app` in one command:

```bash
bash scripts/install.sh && make package-macos
```

## Build from Source (Linux & macOS)

1. Install Blood `0.0.26`, build the minimal local bundle from Forge sources, and install binaries to `~/hero/bin`:

```bash
bash scripts/install.sh
```

2. Configure your OpenRouter API key either directly inside Hero Navigator (`hnav` -> `Settings` -> `AI Provider (OpenRouter)`) or via the env template:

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

Licensed under the OurWorld Open Source License, Version 2.0 (`OWOSL-2.0`; see `LICENSE` and `NOTICE`). Public GitHub or third-party distribution awaits explicit license and maintainer approval.

# blood_release: Local Hero in Blood (Standard & Lite) packaging and E2E suite
.DEFAULT_GOAL := help
SHELL      := /bin/bash

VERSION    := 0.1.20
DEB_ARCH   := amd64
TAR_ARCH   := linux-x86_64

PKG_STD    := hero-blood
PKG_LITE   := hero-blood-lite

BIN_DIR    := $(or $(HERO_BIN),$(PATH_BIN),$(HOME)/hero/bin)
VAR_DIR    := $(or $(HERO_VAR),$(PATH_VAR),$(HOME)/hero/var)
VOICE_DIR  := $(or $(HERO_VOICE_MODELS_DIR),$(VAR_DIR)/voice)
UI_HOME    ?= $(HOME)/.local/blood-ui
WGPU_LIB   := $(UI_HOME)/wgpu/lib/libwgpu_native.so

DIST_DIR   := $(CURDIR)/dist
STAGE_DEB  := $(CURDIR)/target/stage-deb
STAGE_TAR  := $(CURDIR)/target/stage-tarball

TAR_STD_ROOT  := $(PKG_STD)-$(VERSION)-$(TAR_ARCH)
TAR_LITE_ROOT := $(PKG_LITE)-$(VERSION)-$(TAR_ARCH)

DEB_STD    := $(DIST_DIR)/$(PKG_STD)_$(VERSION)_$(DEB_ARCH).deb
DEB_LITE   := $(DIST_DIR)/$(PKG_LITE)_$(VERSION)_$(DEB_ARCH).deb
TAR_STD    := $(DIST_DIR)/$(TAR_STD_ROOT).tar.gz
TAR_LITE   := $(DIST_DIR)/$(TAR_LITE_ROOT).tar.gz

BINS := hnav hoffice hbiz hfoundry hplanner hcommunicator hchat hmail hcal hcontacts hmeet hlab hproc hvoice htts

VOICE_STT_FILES := en-es-it-pt.tzf.gz silero_vad.onnx.gz tinylid.bin.gz tinypar.tpar.gz
VOICE_TTS_FILES := config.json tokenizer.json default-voice.safetensors model.q8.gguf

.PHONY: help fetch-farm package-farm package-linux package-deb package-tarball package-apps package-macos sha256sums check-macos-packager test-e2e clean push

help: ## Show available targets
	@echo "$(PKG_STD) / $(PKG_LITE) $(VERSION): Local Hero in Blood (Apache-2.0)"
	@awk 'BEGIN {FS = ":.*## "} \
	  /^##@ / {printf "\n%s\n", substr($$0, 5)} \
	  /^[a-z][a-z0-9-]*:.*## / {printf "  make %-22s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

##@ Packaging
fetch-farm: ## Fetch & verify linux-x86_64 and macos-arm64 binaries from https://builds.twin.tf/
	@bash "$(CURDIR)/scripts/fetch_farm_bins.sh"

package-farm: fetch-farm ## Package Linux & macOS Standard/Lite bundles and all 23 per-app tarballs from farm binaries
	@set -euo pipefail; \
	rm -rf "$(DIST_DIR)"; \
	mkdir -p "$(DIST_DIR)"; \
	$(MAKE) package-linux HERO_BIN="$(CURDIR)/target/farm-bins/linux-x86_64"; \
	ALLOW_CROSS_MACOS=1 $(MAKE) package-macos HERO_BIN="$(CURDIR)/target/farm-bins/macos-arm64"; \
	TARGET_PLATFORM=linux-x86_64 HERO_BIN="$(CURDIR)/target/farm-bins/linux-x86_64" VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_apps.sh" --strict; \
	TARGET_PLATFORM=macos-arm64 HERO_BIN="$(CURDIR)/target/farm-bins/macos-arm64" VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_apps.sh" --strict; \
	bash "$(CURDIR)/scripts/package_apps.sh" --merge-manifests \
	  "$(DIST_DIR)/apps-manifest-linux-x86_64.json" \
	  "$(DIST_DIR)/apps-manifest-macos-arm64.json" \
	  "$(DIST_DIR)/apps-manifest.json"; \
	$(MAKE) sha256sums

package-linux: package-deb package-tarball sha256sums ## Build Standard & Lite Linux packages (.deb, .tar.gz, SHA256SUMS.txt)

package-deb: ## Build Standard (hero-blood_$(VERSION)_amd64.deb) and Lite (hero-blood-lite_$(VERSION)_amd64.deb)
	@set -euo pipefail; \
	mkdir -p "$(DIST_DIR)"; \
	for variant in standard lite; do \
	  if [ "$$variant" = "standard" ]; then \
	    pkg="$(PKG_STD)"; \
	    deb="$(DEB_STD)"; \
	    conflicts="hero-blood-lite, hero-blood-minimal"; \
	    replaces="hero-blood-lite, hero-blood-minimal"; \
	    provides="hero-blood-minimal"; \
	    summary="Local Hero in Blood with Offline Voice (STT + TTS)"; \
	    extra_desc=" Bundles tinyasr STT and Gradium Phonon 31M TTS models in /opt/hero-blood/share/voice/."; \
	  else \
	    pkg="$(PKG_LITE)"; \
	    deb="$(DEB_LITE)"; \
	    conflicts="hero-blood, hero-blood-minimal"; \
	    replaces="hero-blood, hero-blood-minimal"; \
	    provides="hero-blood, hero-blood-minimal"; \
	    summary="Local Hero in Blood Lite (Voice engines without bundled weights)"; \
	    extra_desc=" Includes hvoice and htts engines; uses OpenRouter voice or 1-click offline download in Settings."; \
	  fi; \
	  stage="$(STAGE_DEB)-$$variant"; \
	  rm -rf "$$stage"; \
	  mkdir -p "$$stage/DEBIAN" \
	    "$$stage/opt/hero-blood/bin" \
	    "$$stage/opt/hero-blood/lib" \
	    "$$stage/opt/hero-blood/share/icons/hicolor/scalable/apps" \
	    "$$stage/opt/hero-blood/share/icons/hicolor/256x256/apps" \
	    "$$stage/opt/hero-blood/share/icons/hicolor/512x512/apps" \
	    "$$stage/usr/local/bin" \
	    "$$stage/usr/share/applications" \
	    "$$stage/usr/share/icons/hicolor/scalable/apps" \
	    "$$stage/usr/share/icons/hicolor/256x256/apps" \
	    "$$stage/usr/share/icons/hicolor/512x512/apps" \
	    "$$stage/usr/share/doc/$$pkg"; \
	  for b in $(BINS); do \
	    test -x "$(BIN_DIR)/$$b" || { echo "ERROR: missing binary $(BIN_DIR)/$$b" >&2; exit 1; }; \
	    install -m 0755 "$(BIN_DIR)/$$b" "$$stage/opt/hero-blood/bin/$$b"; \
	    if command -v patchelf >/dev/null 2>&1; then \
	      patchelf --set-rpath '$$ORIGIN/../lib:/usr/local/lib' "$$stage/opt/hero-blood/bin/$$b" 2>/dev/null || true; \
	    fi; \
	    ln -sf "/opt/hero-blood/bin/$$b" "$$stage/usr/local/bin/$$b"; \
	  done; \
	  if [ -f "$(WGPU_LIB)" ]; then \
	    install -m 0644 "$(WGPU_LIB)" "$$stage/opt/hero-blood/lib/libwgpu_native.so"; \
	  fi; \
	  if [ "$$variant" = "standard" ]; then \
	    mkdir -p "$$stage/opt/hero-blood/share/voice/phonon-31m-en"; \
	    for f in $(VOICE_STT_FILES); do \
	      test -s "$(VOICE_DIR)/$$f" || { echo "ERROR: missing STT model $(VOICE_DIR)/$$f" >&2; exit 1; }; \
	      install -m 0644 "$(VOICE_DIR)/$$f" "$$stage/opt/hero-blood/share/voice/$$f"; \
	    done; \
	    for f in $(VOICE_TTS_FILES); do \
	      test -s "$(VOICE_DIR)/phonon-31m-en/$$f" || { echo "ERROR: missing TTS model $(VOICE_DIR)/phonon-31m-en/$$f" >&2; exit 1; }; \
	      install -m 0644 "$(VOICE_DIR)/phonon-31m-en/$$f" "$$stage/opt/hero-blood/share/voice/phonon-31m-en/$$f"; \
	    done; \
	  fi; \
	  install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$$stage/opt/hero-blood/bin/hero-blood-launch"; \
	  ln -sf "/opt/hero-blood/bin/hero-blood-launch" "$$stage/usr/local/bin/hero-blood-launch"; \
	  ln -sf "/opt/hero-blood/bin/hero-blood-launch" "$$stage/usr/local/bin/heroblood"; \
	  ln -sf "/opt/hero-blood/bin/hero-blood-launch" "$$stage/usr/local/bin/bloodos"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$$stage/usr/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$$stage/usr/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$$stage/usr/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$$stage/opt/hero-blood/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$$stage/opt/hero-blood/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$$stage/opt/hero-blood/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	  python3 "$(CURDIR)/scripts/generate_app_icons.py" \
	    --svg-dir "$$stage/usr/share/icons/hicolor/scalable/apps" \
	    --desktop-dir "$$stage/usr/share/applications" \
	    --exec-prefix "/usr/local/bin"; \
	  cp -a "$$stage/usr/share/icons/hicolor/scalable/apps/hero-blood-"*.svg "$$stage/opt/hero-blood/share/icons/hicolor/scalable/apps/"; \
	  bash "$(CURDIR)/scripts/collect_books.sh" "$$stage/opt/hero-blood/share/books"; \
	  install -m 0644 "$(CURDIR)/LICENSE" "$$stage/opt/hero-blood/LICENSE"; \
	  install -m 0644 "$(CURDIR)/NOTICE" "$$stage/opt/hero-blood/NOTICE"; \
	  printf '%s\n' "$(VERSION)" > "$$stage/opt/hero-blood/VERSION"; \
	  install -m 0644 "$(CURDIR)/LICENSE" "$$stage/usr/share/doc/$$pkg/LICENSE"; \
	  install -m 0644 "$(CURDIR)/NOTICE" "$$stage/usr/share/doc/$$pkg/NOTICE"; \
	  { cat "$(CURDIR)/LICENSE"; printf '\n---\n\n'; cat "$(CURDIR)/NOTICE"; } > "$$stage/usr/share/doc/$$pkg/copyright"; \
	  chmod 0644 "$$stage/usr/share/doc/$$pkg/copyright"; \
	  printf '%s\n' \
	    '[Desktop Entry]' \
	    'Version=1.0' \
	    'Type=Application' \
	    'Name=Hero Blood Navigator' \
	    "Comment=$$summary" \
	    'Exec=/usr/local/bin/hero-blood-launch' \
	    'Icon=hero-blood-navigator' \
	    'Terminal=false' \
	    'Categories=Utility;Office;Development;' \
	    'StartupNotify=true' \
	    'StartupWMClass=hnav' \
	    > "$$stage/usr/share/applications/hero-blood-navigator.desktop"; \
	  chmod 0644 "$$stage/usr/share/applications/hero-blood-navigator.desktop"; \
	  printf '%s\n' \
	    '[Desktop Entry]' \
	    'Version=1.0' \
	    'Type=Application' \
	    'Name=Hero Blood Navigator' \
	    "Comment=$$summary" \
	    'Exec=/usr/local/bin/hero-blood-launch' \
	    'Icon=hero-blood-navigator' \
	    'Terminal=false' \
	    'NoDisplay=true' \
	    'Categories=Utility;Office;Development;' \
	    'StartupNotify=true' \
	    'StartupWMClass=blood-navigator' \
	    > "$$stage/usr/share/applications/blood-navigator.desktop"; \
	  chmod 0644 "$$stage/usr/share/applications/blood-navigator.desktop"; \
	  INSTALLED_KB=$$(du -sk "$$stage/opt" | awk '{print $$1}'); \
	  printf '%s\n' \
	    "Package: $$pkg" \
	    "Version: $(VERSION)" \
	    "Section: utils" \
	    "Priority: optional" \
	    "Architecture: $(DEB_ARCH)" \
	    "Installed-Size: $$INSTALLED_KB" \
	    "Conflicts: $$conflicts" \
	    "Replaces: $$replaces" \
	    "Provides: $$provides" \
	    "Depends: libc6 (>= 2.31), curl, ca-certificates, libvulkan1, mesa-vulkan-drivers | vulkan-icd, screen, libwayland-client0, libxkbcommon0, libxcb1, libxcb-randr0, libharfbuzz0b, libfontconfig1, libfreetype6" \
	    "Suggests: alsa-utils | pulseaudio-utils" \
	    "Maintainer: Incubaid NV <opensource@ourworld.tf>" \
	    "Description: $$summary" \
	    " Self-contained local Hero workspace written in Blood 0.0.29 with zero" \
	    " external Hero cloud dependencies. Includes Hero Navigator (hnav), Office" \
	    " (hoffice), Business (hbiz), Foundry (hfoundry)," \
	    " Planner (hplanner), Communicator (hcommunicator/hchat), Mail (hmail)," \
	    " Calendar (hcal), Contacts (hcontacts), Meet (hmeet), Lab" \
	    " (hlab), Process Manager (hproc), pure-Blood offline STT (hvoice)" \
	    " and Gradium Phonon 31M TTS (htts), plus the zero-terminal desktop" \
	    " launcher (heroblood / bloodos / hero-blood-launch)." \
	    "$$extra_desc" \
	    " Licensed under the Apache License, Version 2.0 (Apache-2.0)." \
	    > "$$stage/DEBIAN/control"; \
	  chmod 0755 "$$stage/DEBIAN"; \
	  chmod 0644 "$$stage/DEBIAN/control"; \
	  printf '%s\n' \
	    '#!/bin/sh' \
	    'set -e' \
	    'if command -v gtk-update-icon-cache >/dev/null 2>&1; then' \
	    '  gtk-update-icon-cache -q /usr/share/icons/hicolor || true' \
	    'fi' \
	    'if command -v update-desktop-database >/dev/null 2>&1; then' \
	    '  update-desktop-database -q /usr/share/applications || true' \
	    'fi' \
	    > "$$stage/DEBIAN/postinst"; \
	  chmod 0755 "$$stage/DEBIAN/postinst"; \
	  dpkg-deb --build --root-owner-group "$$stage" "$$deb"; \
	  rm -rf "$$stage"; \
	  ls -lh "$$deb"; \
	done

package-tarball: ## Build Standard and Lite Linux .tar.gz archives
	@set -euo pipefail; \
	mkdir -p "$(DIST_DIR)"; \
	for variant in standard lite; do \
	  if [ "$$variant" = "standard" ]; then \
	    root="$(TAR_STD_ROOT)"; \
	    tarfile="$(TAR_STD)"; \
	  else \
	    root="$(TAR_LITE_ROOT)"; \
	    tarfile="$(TAR_LITE)"; \
	  fi; \
	  stage="$(STAGE_TAR)-$$variant"; \
	  rm -rf "$$stage"; \
	  mkdir -p "$$stage/$$root/bin" "$$stage/$$root/lib" \
	    "$$stage/$$root/share/applications" \
	    "$$stage/$$root/share/icons/hicolor/scalable/apps" \
	    "$$stage/$$root/share/icons/hicolor/256x256/apps" \
	    "$$stage/$$root/share/icons/hicolor/512x512/apps"; \
	  for b in $(BINS); do \
	    test -x "$(BIN_DIR)/$$b" || { echo "ERROR: missing binary $(BIN_DIR)/$$b" >&2; exit 1; }; \
	    install -m 0755 "$(BIN_DIR)/$$b" "$$stage/$$root/bin/$$b"; \
	    if command -v patchelf >/dev/null 2>&1; then \
	      patchelf --set-rpath '$$ORIGIN/../lib:/usr/local/lib' "$$stage/$$root/bin/$$b" 2>/dev/null || true; \
	    fi; \
	  done; \
	  if [ -f "$(WGPU_LIB)" ]; then \
	    install -m 0644 "$(WGPU_LIB)" "$$stage/$$root/lib/libwgpu_native.so"; \
	  fi; \
	  if [ "$$variant" = "standard" ]; then \
	    mkdir -p "$$stage/$$root/share/voice/phonon-31m-en"; \
	    for f in $(VOICE_STT_FILES); do \
	      test -s "$(VOICE_DIR)/$$f" || { echo "ERROR: missing STT model $(VOICE_DIR)/$$f" >&2; exit 1; }; \
	      install -m 0644 "$(VOICE_DIR)/$$f" "$$stage/$$root/share/voice/$$f"; \
	    done; \
	    for f in $(VOICE_TTS_FILES); do \
	      test -s "$(VOICE_DIR)/phonon-31m-en/$$f" || { echo "ERROR: missing TTS model $(VOICE_DIR)/phonon-31m-en/$$f" >&2; exit 1; }; \
	      install -m 0644 "$(VOICE_DIR)/phonon-31m-en/$$f" "$$stage/$$root/share/voice/phonon-31m-en/$$f"; \
	    done; \
	  fi; \
	  install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$$stage/$$root/hero-blood-launch"; \
	  ln -sf "hero-blood-launch" "$$stage/$$root/heroblood"; \
	  ln -sf "hero-blood-launch" "$$stage/$$root/bloodos"; \
	  install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$$stage/$$root/bin/hero-blood-launch"; \
	  ln -sf "hero-blood-launch" "$$stage/$$root/bin/heroblood"; \
	  ln -sf "hero-blood-launch" "$$stage/$$root/bin/bloodos"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$$stage/$$root/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$$stage/$$root/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	  install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$$stage/$$root/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	  python3 "$(CURDIR)/scripts/generate_app_icons.py" \
	    --svg-dir "$$stage/$$root/share/icons/hicolor/scalable/apps" \
	    --desktop-dir "$$stage/$$root/share/applications"; \
	  printf '%s\n' \
	    '[Desktop Entry]' \
	    'Version=1.0' \
	    'Type=Application' \
	    'Name=Hero Blood Navigator' \
	    'Exec=hero-blood-launch' \
	    'Icon=hero-blood-navigator' \
	    'Terminal=false' \
	    'NoDisplay=true' \
	    'Categories=Utility;Office;Development;' \
	    'StartupNotify=true' \
	    'StartupWMClass=blood-navigator' \
	    > "$$stage/$$root/share/applications/blood-navigator.desktop"; \
	  chmod 0644 "$$stage/$$root/share/applications/blood-navigator.desktop"; \
	  bash "$(CURDIR)/scripts/collect_books.sh" "$$stage/$$root/share/books"; \
	  install -m 0644 "$(CURDIR)/README.md" "$$stage/$$root/README.md"; \
	  install -m 0644 "$(CURDIR)/LICENSE" "$$stage/$$root/LICENSE"; \
	  install -m 0644 "$(CURDIR)/NOTICE" "$$stage/$$root/NOTICE"; \
	  printf '%s\n' "$(VERSION)" > "$$stage/$$root/VERSION"; \
	  install -m 0644 "$(CURDIR)/openrouter.env.example" "$$stage/$$root/openrouter.env.example"; \
	  tar -C "$$stage" -czf "$$tarfile" "$$root"; \
	  rm -rf "$$stage"; \
	  ls -lh "$$tarfile"; \
	done

package-apps: ## Build standalone per-app binary tarballs and dist/apps-manifest.json
	@HERO_BIN="$(BIN_DIR)" VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_apps.sh"

package-macos: ## Build Standard & Lite macOS arm64 .app bundles (Darwin arm64)
	@HERO_BIN="$(BIN_DIR)" HERO_VOICE_MODELS_DIR="$(VOICE_DIR)" BLOOD_UI_HOME="$(UI_HOME)" VERSION="$(VERSION)" VARIANT="$(or $(VARIANT),all)" bash "$(CURDIR)/scripts/package_macos.sh"

sha256sums: ## Write dist/SHA256SUMS.txt for all Linux release artifacts
	@set -euo pipefail; \
	mkdir -p "$(DIST_DIR)"; \
	(cd "$(DIST_DIR)" && { \
	  SUM_FILES=( \
	    "$(PKG_STD)_$(VERSION)_$(DEB_ARCH).deb" \
	    "$(PKG_LITE)_$(VERSION)_$(DEB_ARCH).deb" \
	    "$(TAR_STD_ROOT).tar.gz" \
	    "$(TAR_LITE_ROOT).tar.gz" \
	  ); \
	  shopt -s nullglob; \
	  for f in app-*-$(VERSION)-$(TAR_ARCH).tar.gz apps-manifest.json; do \
	    if [ -f "$$f" ]; then SUM_FILES+=("$$f"); fi; \
	  done; \
	  sha256sum "$${SUM_FILES[@]}" > SHA256SUMS.txt; \
	}); \
	cat "$(DIST_DIR)/SHA256SUMS.txt"

check-macos-packager: ## Dry-run macOS packager syntax, Standard+Lite bundle layout, and Info.plist XML check
	@VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_macos.sh" --check

##@ Verification
test-e2e: ## Verify Standard & Lite .deb, .tar.gz, extracted hnav --debug ui_check, and scripts/test_e2e.sh
	@set -euo pipefail; \
	for f in "$(DEB_STD)" "$(DEB_LITE)" "$(TAR_STD)" "$(TAR_LITE)"; do \
	  test -f "$$f" || { echo "ERROR: missing $$f; run make package-linux first" >&2; exit 1; }; \
	done; \
	for pair in "$(PKG_STD):$(DEB_STD):standard" "$(PKG_LITE):$(DEB_LITE):lite"; do \
	  pkg="$${pair%%:*}"; rest="$${pair#*:}"; deb="$${rest%%:*}"; mode="$${rest#*:}"; \
	  echo "==> Verifying $$deb ($$mode)"; \
	  dpkg-deb --info "$$deb"; \
	  DEB_LIST="$$(dpkg-deb --contents "$$deb")"; \
	  for b in $(BINS); do \
	    grep -q "/opt/hero-blood/bin/$$b" <<<"$$DEB_LIST" || { echo "ERROR: $$deb missing $$b" >&2; exit 1; }; \
	  done; \
	  grep -q "/opt/hero-blood/LICENSE" <<<"$$DEB_LIST"; \
	  grep -q "/opt/hero-blood/NOTICE" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/doc/$$pkg/LICENSE" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/doc/$$pkg/NOTICE" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/doc/$$pkg/copyright" <<<"$$DEB_LIST"; \
	  grep -q "/usr/local/bin/hero-blood-launch" <<<"$$DEB_LIST"; \
	  grep -q "/usr/local/bin/heroblood" <<<"$$DEB_LIST"; \
	  grep -q "/usr/local/bin/bloodos" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/applications/hero-blood-navigator.desktop" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/applications/hero-blood-cad.desktop" <<<"$$DEB_LIST"; \
	  grep -q "/usr/share/icons/hicolor/scalable/apps/hero-blood-cad.svg" <<<"$$DEB_LIST"; \
	  grep -q "/opt/hero-blood/share/books/blood_navigator/docs/.collection_docs" <<<"$$DEB_LIST"; \
	  if [ "$$mode" = "standard" ]; then \
	    grep -q "/opt/hero-blood/share/voice/en-es-it-pt.tzf.gz" <<<"$$DEB_LIST"; \
	    grep -q "/opt/hero-blood/share/voice/silero_vad.onnx.gz" <<<"$$DEB_LIST"; \
	    grep -q "/opt/hero-blood/share/voice/tinylid.bin.gz" <<<"$$DEB_LIST"; \
	    grep -q "/opt/hero-blood/share/voice/tinypar.tpar.gz" <<<"$$DEB_LIST"; \
	    grep -q "/opt/hero-blood/share/voice/phonon-31m-en/model.q8.gguf" <<<"$$DEB_LIST"; \
	    if grep -q "nl-sv-no-da-is-af" <<<"$$DEB_LIST"; then echo "ERROR: unexpected extra language pack in $$deb" >&2; exit 1; fi; \
	  else \
	    if grep -q "/opt/hero-blood/share/voice/" <<<"$$DEB_LIST"; then echo "ERROR: Lite $$deb must not bundle voice weights" >&2; exit 1; fi; \
	  fi; \
	done; \
	echo "==> Verifying Standard and Lite .tar.gz archives"; \
	TAR_STD_LIST="$$(tar -tzf "$(TAR_STD)")"; \
	grep -q "$(TAR_STD_ROOT)/bin/hnav" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hbiz" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hproc" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/heroblood" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bloodos" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hchat" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hmail" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hcal" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hcontacts" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hmeet" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/hvoice" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/bin/htts" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/share/voice/en-es-it-pt.tzf.gz" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/share/voice/phonon-31m-en/model.q8.gguf" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/share/books/blood_navigator/docs/.collection_docs" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/share/icons/hicolor/scalable/apps/hero-blood-cad.svg" <<<"$$TAR_STD_LIST"; \
	grep -q "$(TAR_STD_ROOT)/share/applications/hero-blood-cad.desktop" <<<"$$TAR_STD_LIST"; \
	TAR_LITE_LIST="$$(tar -tzf "$(TAR_LITE)")"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hnav" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hbiz" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hproc" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/heroblood" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bloodos" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hmeet" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hmail" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hcal" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hcontacts" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/hvoice" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/bin/htts" <<<"$$TAR_LITE_LIST"; \
	grep -q "$(TAR_LITE_ROOT)/share/books/blood_navigator/docs/.collection_docs" <<<"$$TAR_LITE_LIST"; \
	if grep -q "share/voice/" <<<"$$TAR_LITE_LIST"; then echo "ERROR: Lite tarball must not bundle voice weights" >&2; exit 1; fi; \
	TEST_DIR="$(VAR_DIR)/tmp/test_blood_release"; \
	cleanup() { rm -rf "$$TEST_DIR"; }; \
	trap cleanup EXIT; \
	rm -rf "$$TEST_DIR"; \
	mkdir -p "$$TEST_DIR"; \
	tar -xzf "$(TAR_STD)" -C "$$TEST_DIR"; \
	EXTRACTED_BIN="$$TEST_DIR/$(TAR_STD_ROOT)/bin"; \
	test -x "$$TEST_DIR/$(TAR_STD_ROOT)/hero-blood-launch"; \
	test -L "$$TEST_DIR/$(TAR_STD_ROOT)/heroblood"; \
	test -L "$$TEST_DIR/$(TAR_STD_ROOT)/bloodos"; \
	grep -q "v$(VERSION)" <<<"$$( "$$TEST_DIR/$(TAR_STD_ROOT)/heroblood" --version )"; \
	grep -q "v$(VERSION)" <<<"$$( "$$EXTRACTED_BIN/hnav" --version )"; \
	echo "==> Verifying extracted Standard hnav and hero-blood-launch --debug ui_check"; \
	HERO_BIN="$$EXTRACTED_BIN" HERO_HNAV="$$EXTRACTED_BIN/hnav" HERO_LAUNCH="$$TEST_DIR/$(TAR_STD_ROOT)/hero-blood-launch" HERO_BUNDLE_MODE="standard" bash "$(CURDIR)/scripts/test_e2e.sh"; \
	echo "PASS: blood_release Standard & Lite packages and E2E verification complete"

##@ Housekeeping
clean: ## Remove staging target/ and dist/ artifacts
	@rm -rf "$(CURDIR)/target" "$(DIST_DIR)"

push: ## Commit and push via lab
	@lab repo push -m "$(or $(M),Update blood_release)"

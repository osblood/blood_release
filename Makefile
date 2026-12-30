# blood_release: Minimal Local Hero in Blood (OpenRouter-only) packaging and E2E suite
.DEFAULT_GOAL := help
SHELL      := /bin/bash

PKG_NAME   := hero-blood-minimal
VERSION    := 0.1.3
DEB_ARCH   := amd64
TAR_ARCH   := linux-x86_64

BIN_DIR    := $(or $(HERO_BIN),$(PATH_BIN),$(HOME)/hero/bin)
VAR_DIR    := $(or $(HERO_VAR),$(PATH_VAR),$(HOME)/hero/var)
UI_HOME    ?= $(HOME)/.local/blood-ui
WGPU_LIB   := $(UI_HOME)/wgpu/lib/libwgpu_native.so

DIST_DIR   := $(CURDIR)/dist
STAGE_DEB  := $(CURDIR)/target/stage-deb
STAGE_TAR  := $(CURDIR)/target/stage-tarball
TAR_ROOT   := $(PKG_NAME)-$(VERSION)-$(TAR_ARCH)

DEB_FILE   := $(DIST_DIR)/$(PKG_NAME)_$(VERSION)_$(DEB_ARCH).deb
TAR_FILE   := $(DIST_DIR)/$(TAR_ROOT).tar.gz

BINS := hnav hoffice hfoundry hfoundry_ui hplanner hplanner_ui hcommunicator hchat hlab hlab_ui

.PHONY: help package-linux package-deb package-tarball package-macos check-macos-packager test-e2e clean push

help: ## Show available targets
	@echo "$(PKG_NAME) $(VERSION): Minimal Local Hero in Blood (OpenRouter-only)"
	@awk 'BEGIN {FS = ":.*## "} \
	  /^##@ / {printf "\n%s\n", substr($$0, 5)} \
	  /^[a-z][a-z0-9-]*:.*## / {printf "  make %-18s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

##@ Packaging
package-linux: package-deb package-tarball ## Build both Linux packages (.deb and .tar.gz)

package-deb: ## Build dist/hero-blood-minimal_0.1.3_amd64.deb
	@set -euo pipefail; \
	rm -rf "$(STAGE_DEB)"; \
	mkdir -p "$(DIST_DIR)" "$(STAGE_DEB)/DEBIAN" \
	  "$(STAGE_DEB)/opt/hero-blood/bin" \
	  "$(STAGE_DEB)/opt/hero-blood/lib" \
	  "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/scalable/apps" \
	  "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/256x256/apps" \
	  "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/512x512/apps" \
	  "$(STAGE_DEB)/usr/local/bin" \
	  "$(STAGE_DEB)/usr/share/applications" \
	  "$(STAGE_DEB)/usr/share/icons/hicolor/scalable/apps" \
	  "$(STAGE_DEB)/usr/share/icons/hicolor/256x256/apps" \
	  "$(STAGE_DEB)/usr/share/icons/hicolor/512x512/apps" \
	  "$(STAGE_DEB)/usr/share/doc/$(PKG_NAME)"; \
	for b in $(BINS); do \
	  test -x "$(BIN_DIR)/$$b" || { echo "ERROR: missing binary $(BIN_DIR)/$$b" >&2; exit 1; }; \
	  install -m 0755 "$(BIN_DIR)/$$b" "$(STAGE_DEB)/opt/hero-blood/bin/$$b"; \
	  if command -v patchelf >/dev/null 2>&1; then \
	    patchelf --set-rpath '$$ORIGIN/../lib:/usr/local/lib' "$(STAGE_DEB)/opt/hero-blood/bin/$$b" 2>/dev/null || true; \
	  fi; \
	  ln -sf "/opt/hero-blood/bin/$$b" "$(STAGE_DEB)/usr/local/bin/$$b"; \
	done; \
	if [ -f "$(WGPU_LIB)" ]; then \
	  install -m 0644 "$(WGPU_LIB)" "$(STAGE_DEB)/opt/hero-blood/lib/libwgpu_native.so"; \
	fi; \
	install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$(STAGE_DEB)/opt/hero-blood/bin/hero-blood-launch"; \
	ln -sf "/opt/hero-blood/bin/hero-blood-launch" "$(STAGE_DEB)/usr/local/bin/hero-blood-launch"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$(STAGE_DEB)/usr/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$(STAGE_DEB)/usr/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$(STAGE_DEB)/usr/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$(STAGE_DEB)/opt/hero-blood/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/LICENSE" "$(STAGE_DEB)/opt/hero-blood/LICENSE"; \
	install -m 0644 "$(CURDIR)/NOTICE" "$(STAGE_DEB)/opt/hero-blood/NOTICE"; \
	install -m 0644 "$(CURDIR)/LICENSE" "$(STAGE_DEB)/usr/share/doc/$(PKG_NAME)/LICENSE"; \
	install -m 0644 "$(CURDIR)/NOTICE" "$(STAGE_DEB)/usr/share/doc/$(PKG_NAME)/NOTICE"; \
	{ cat "$(CURDIR)/LICENSE"; printf '\n---\n\n'; cat "$(CURDIR)/NOTICE"; } > "$(STAGE_DEB)/usr/share/doc/$(PKG_NAME)/copyright"; \
	chmod 0644 "$(STAGE_DEB)/usr/share/doc/$(PKG_NAME)/copyright"; \
	printf '%s\n' \
	  '[Desktop Entry]' \
	  'Version=1.0' \
	  'Type=Application' \
	  'Name=Hero Blood Navigator' \
	  'Comment=Minimal Local Hero in Blood (OpenRouter-only)' \
	  'Exec=/usr/local/bin/hero-blood-launch' \
	  'Icon=hero-blood-navigator' \
	  'Terminal=false' \
	  'Categories=Utility;Office;Development;' \
	  'StartupNotify=true' \
	  'StartupWMClass=hnav' \
	  > "$(STAGE_DEB)/usr/share/applications/hero-blood-navigator.desktop"; \
	chmod 0644 "$(STAGE_DEB)/usr/share/applications/hero-blood-navigator.desktop"; \
	INSTALLED_KB=$$(du -sk "$(STAGE_DEB)/opt" | awk '{print $$1}'); \
	printf '%s\n' \
	  "Package: $(PKG_NAME)" \
	  "Version: $(VERSION)" \
	  "Section: utils" \
	  "Priority: optional" \
	  "Architecture: $(DEB_ARCH)" \
	  "Installed-Size: $$INSTALLED_KB" \
	  "Depends: libc6 (>= 2.31), curl, ca-certificates, libvulkan1, mesa-vulkan-drivers | vulkan-icd, screen, libwayland-client0, libxkbcommon0, libxcb1, libxcb-randr0, libharfbuzz0b, libfontconfig1, libfreetype6" \
	  "Suggests: alsa-utils | pulseaudio-utils" \
	  "Maintainer: Incubaid NV <opensource@ourworld.tf>" \
	  "Description: Minimal Local Hero in Blood (OpenRouter-only)" \
	  " Self-contained local Hero workspace written in Blood 0.0.28 with zero" \
	  " external Hero cloud dependencies. Includes Hero Navigator (hnav), Office" \
	  " (hoffice), Foundry (hfoundry/hfoundry_ui), Planner (hplanner/hplanner_ui)," \
	  " Communicator (hcommunicator/hchat), Lab (hlab/hlab_ui), and the" \
	  " zero-terminal desktop launcher (hero-blood-launch)." \
	  " All cloud AI calls route through OpenRouter (OPENROUTER_API_KEY)." \
	  " Licensed under the Apache License, Version 2.0 (Apache-2.0)." \
	  > "$(STAGE_DEB)/DEBIAN/control"; \
	chmod 0755 "$(STAGE_DEB)/DEBIAN"; \
	chmod 0644 "$(STAGE_DEB)/DEBIAN/control"; \
	printf '%s\n' \
	  '#!/bin/sh' \
	  'set -e' \
	  'if command -v gtk-update-icon-cache >/dev/null 2>&1; then' \
	  '  gtk-update-icon-cache -q /usr/share/icons/hicolor || true' \
	  'fi' \
	  'if command -v update-desktop-database >/dev/null 2>&1; then' \
	  '  update-desktop-database -q /usr/share/applications || true' \
	  'fi' \
	  > "$(STAGE_DEB)/DEBIAN/postinst"; \
	chmod 0755 "$(STAGE_DEB)/DEBIAN/postinst"; \
	dpkg-deb --build --root-owner-group "$(STAGE_DEB)" "$(DEB_FILE)"; \
	rm -rf "$(STAGE_DEB)"; \
	ls -lh "$(DEB_FILE)"

package-tarball: ## Build dist/hero-blood-minimal-0.1.3-linux-x86_64.tar.gz
	@set -euo pipefail; \
	rm -rf "$(STAGE_TAR)"; \
	mkdir -p "$(DIST_DIR)" "$(STAGE_TAR)/$(TAR_ROOT)/bin" "$(STAGE_TAR)/$(TAR_ROOT)/lib" \
	  "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/scalable/apps" \
	  "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/256x256/apps" \
	  "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/512x512/apps"; \
	for b in $(BINS); do \
	  test -x "$(BIN_DIR)/$$b" || { echo "ERROR: missing binary $(BIN_DIR)/$$b" >&2; exit 1; }; \
	  install -m 0755 "$(BIN_DIR)/$$b" "$(STAGE_TAR)/$(TAR_ROOT)/bin/$$b"; \
	  if command -v patchelf >/dev/null 2>&1; then \
	    patchelf --set-rpath '$$ORIGIN/../lib:/usr/local/lib' "$(STAGE_TAR)/$(TAR_ROOT)/bin/$$b" 2>/dev/null || true; \
	  fi; \
	done; \
	if [ -f "$(WGPU_LIB)" ]; then \
	  install -m 0644 "$(WGPU_LIB)" "$(STAGE_TAR)/$(TAR_ROOT)/lib/libwgpu_native.so"; \
	fi; \
	install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$(STAGE_TAR)/$(TAR_ROOT)/hero-blood-launch"; \
	install -m 0755 "$(CURDIR)/scripts/hero-blood-launch" "$(STAGE_TAR)/$(TAR_ROOT)/bin/hero-blood-launch"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.svg" "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator-256.png" "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/256x256/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/assets/hero-blood-navigator.png" "$(STAGE_TAR)/$(TAR_ROOT)/share/icons/hicolor/512x512/apps/hero-blood-navigator.png"; \
	install -m 0644 "$(CURDIR)/README.md" "$(STAGE_TAR)/$(TAR_ROOT)/README.md"; \
	install -m 0644 "$(CURDIR)/LICENSE" "$(STAGE_TAR)/$(TAR_ROOT)/LICENSE"; \
	install -m 0644 "$(CURDIR)/NOTICE" "$(STAGE_TAR)/$(TAR_ROOT)/NOTICE"; \
	install -m 0644 "$(CURDIR)/openrouter.env.example" "$(STAGE_TAR)/$(TAR_ROOT)/openrouter.env.example"; \
	tar -C "$(STAGE_TAR)" -czf "$(TAR_FILE)" "$(TAR_ROOT)"; \
	rm -rf "$(STAGE_TAR)"; \
	ls -lh "$(TAR_FILE)"

package-macos: ## Build dist/Hero-Blood-Minimal-0.1.3-macos-arm64.{zip,tar.gz} (Darwin arm64)
	@HERO_BIN="$(BIN_DIR)" BLOOD_UI_HOME="$(UI_HOME)" VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_macos.sh"

check-macos-packager: ## Dry-run macOS packager syntax, bundle layout, and Info.plist XML check
	@VERSION="$(VERSION)" bash "$(CURDIR)/scripts/package_macos.sh" --check

##@ Verification
test-e2e: ## Verify .deb, .tar.gz, extracted hnav --debug ui_check, and scripts/test_e2e.sh
	@set -euo pipefail; \
	test -f "$(DEB_FILE)" || { echo "ERROR: missing $(DEB_FILE); run make package-deb first" >&2; exit 1; }; \
	test -f "$(TAR_FILE)" || { echo "ERROR: missing $(TAR_FILE); run make package-tarball first" >&2; exit 1; }; \
	echo "==> Verifying .deb metadata and contents"; \
	dpkg-deb --info "$(DEB_FILE)"; \
	DEB_LIST="$$(dpkg-deb --contents "$(DEB_FILE)")"; \
	grep -q "/opt/hero-blood/bin/hnav" <<<"$$DEB_LIST"; \
	grep -q "/opt/hero-blood/LICENSE" <<<"$$DEB_LIST"; \
	grep -q "/opt/hero-blood/NOTICE" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/doc/$(PKG_NAME)/LICENSE" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/doc/$(PKG_NAME)/NOTICE" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/doc/$(PKG_NAME)/copyright" <<<"$$DEB_LIST"; \
	grep -q "/usr/local/bin/hero-blood-launch" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/applications/hero-blood-navigator.desktop" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/icons/hicolor/256x256/apps/hero-blood-navigator.png" <<<"$$DEB_LIST"; \
	grep -q "/usr/share/icons/hicolor/512x512/apps/hero-blood-navigator.png" <<<"$$DEB_LIST"; \
	DESKTOP_TXT="$$(dpkg-deb --fsys-tarfile "$(DEB_FILE)" | tar -xO ./usr/share/applications/hero-blood-navigator.desktop)"; \
	grep -Fxq "Name=Hero Blood Navigator" <<<"$$DESKTOP_TXT"; \
	grep -Fxq "Icon=hero-blood-navigator" <<<"$$DESKTOP_TXT"; \
	grep -Fxq "StartupWMClass=hnav" <<<"$$DESKTOP_TXT"; \
	echo "==> Verifying .tar.gz archive listing"; \
	TAR_LIST="$$(tar -tzf "$(TAR_FILE)")"; \
	grep -q "$(TAR_ROOT)/hero-blood-launch" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/bin/hnav" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/share/icons/hicolor/scalable/apps/hero-blood-navigator.svg" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/share/icons/hicolor/256x256/apps/hero-blood-navigator.png" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/README.md" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/LICENSE" <<<"$$TAR_LIST"; \
	grep -q "$(TAR_ROOT)/NOTICE" <<<"$$TAR_LIST"; \
	TEST_DIR="$(VAR_DIR)/tmp/test_blood_release"; \
	cleanup() { rm -rf "$$TEST_DIR"; }; \
	trap cleanup EXIT; \
	rm -rf "$$TEST_DIR"; \
	mkdir -p "$$TEST_DIR"; \
	tar -xzf "$(TAR_FILE)" -C "$$TEST_DIR"; \
	EXTRACTED_BIN="$$TEST_DIR/$(TAR_ROOT)/bin"; \
	test -x "$$TEST_DIR/$(TAR_ROOT)/hero-blood-launch"; \
	echo "==> Verifying extracted hnav and hero-blood-launch --debug ui_check"; \
	HERO_BIN="$$EXTRACTED_BIN" HERO_HNAV="$$EXTRACTED_BIN/hnav" HERO_LAUNCH="$$TEST_DIR/$(TAR_ROOT)/hero-blood-launch" bash "$(CURDIR)/scripts/test_e2e.sh"; \
	echo "PASS: blood_release package and E2E verification complete"

##@ Housekeeping
clean: ## Remove staging target/ and dist/ artifacts
	@rm -rf "$(CURDIR)/target" "$(DIST_DIR)"

push: ## Commit and push via lab
	@lab repo push -m "$(or $(M),Update blood_release)"

SHELL := /bin/bash
REPO_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
ISO ?= $(REPO_DIR)/ubuntu-24.04-desktop-amd64.iso
OUT ?= $(REPO_DIR)/dist/ShivaayOS-1.0-amd64.iso
CLI := python3 tools/shivaay-cli/shivaay

.DEFAULT_GOAL := help
.PHONY: help validate syntax python-check config-check cli-smoke dry-run test build asset clean

help:
	@echo "ShivaayOS make targets"
	@echo "  make validate     Full local validation (syntax, python compile, configs, CLI smoke, dry-run)"
	@echo "  make test         CLI smoke tests only"
	@echo "  make dry-run      Run scripts/build-iso.sh --dry-run"
	@echo "  make build        Build the ISO (sudo; ISO=$(ISO) OUT=$(OUT))"
	@echo "  make asset        Regenerate the Plymouth logo PNG"
	@echo "  make clean        Remove dist/, caches and __pycache__"

validate: syntax python-check config-check cli-smoke dry-run
	@echo "All validation checks passed."

syntax:
	bash -n scripts/build-iso.sh
	bash -n scripts/customize-chroot.sh
	bash -n gnome/terminal/shivaay-bashrc.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S error -x scripts/*.sh gnome/terminal/shivaay-bashrc.sh; else echo "shellcheck not installed; skipping"; fi
	@echo "Shell syntax OK"

python-check:
	python3 -m py_compile tools/shivaay-cli/shivaay tools/shivaay-welcome/shivaay_welcome.py tools/asset-gen/make_plymouth_logo.py
	@echo "Python compile OK"

config-check:
	python3 -c 'import json; json.load(open("branding/fastfetch/config.jsonc")); print("fastfetch config OK")'
	@for f in packages/apt-core.txt packages/apt-cs-dev.txt packages/flatpak-apps.txt; do grep -qE '^[[:space:]]*[^#[:space:]]' "$$f" || { echo "empty package list: $$f"; exit 1; }; done
	@echo "Config and package lists OK"

cli-smoke:
	$(CLI) --version
	$(CLI) fetch
	$(CLI) doctor
	$(CLI) cheatsheet git >/dev/null
	$(CLI) cheatsheet linux >/dev/null
	$(CLI) cheatsheet docker >/dev/null
	$(CLI) cheatsheet gcc >/dev/null
	$(CLI) cheatsheet python >/dev/null
	$(CLI) cheatsheet sql >/dev/null
	$(CLI) setup-dev web >/dev/null
	$(CLI) study domains >/dev/null
	python3 tools/shivaay-welcome/shivaay_welcome.py --version
	@echo "CLI smoke tests OK"

dry-run:
	bash scripts/build-iso.sh --dry-run

test: cli-smoke
	@echo "Tests passed."

build:
	sudo ./scripts/build-iso.sh --iso "$(ISO)" --out "$(OUT)"

asset:
	python3 tools/asset-gen/make_plymouth_logo.py branding/plymouth/shivaayos/logo.png

clean:
	rm -rf dist build work tmp
	find . -type d -name '__pycache__' -prune -exec rm -rf {} +
	find . -type f -name '*.pyc' -delete
	@echo "Cleaned."

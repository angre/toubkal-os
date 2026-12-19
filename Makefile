SHELL := /bin/bash

VERSION ?= dev
ISO ?= dist/toubkal-os-$(VERSION)-amd64.iso

.PHONY: help lint test-packages packages iso smoke manifest

help:
	@printf '%s\n' \
	  'make lint           Vérifications statiques des scripts et recettes' \
	  'make test-packages  Vérifier les listes de paquets' \
	  'make packages       Valider les paquets déclarés (aucun paquet Debian personnalisé pour le moment)' \
	  'sudo make iso       Construire une ISO Live Ubuntu noble amd64' \
	  'make manifest ISO=dist/toubkal-os-<version>-amd64.iso' \
	  'make smoke ISO=...  Échoue explicitement tant que le smoke QEMU n’est pas implémenté'

lint:
	@command -v shellcheck >/dev/null || { echo 'shellcheck est requis (sudo apt install shellcheck)' >&2; exit 1; }
	@find . -type f -name '*.sh' -print0 | xargs -0 -r shellcheck
	@python3 -m py_compile tests/test_package_lists.py

test-packages:
	@python3 -m unittest discover -s tests -p 'test_*.py' -v

packages: test-packages
	@echo 'Listes de paquets validées ; aucun paquet Debian personnalisé défini.'

iso:
	@command -v lb >/dev/null || { echo 'live-build est requis (sudo apt install live-build)' >&2; exit 1; }
	@test "$$(id -u)" -eq 0 || { echo 'La construction live-build doit être lancée avec sudo.' >&2; exit 1; }
	@mkdir -p dist
	@cd build && lb config \
	  --distribution noble \
	  --architectures amd64 \
	  --binary-images iso-hybrid \
	  --archive-areas 'main universe' \
	  --mirror-bootstrap http://archive.ubuntu.com/ubuntu/ \
	  --mirror-chroot http://archive.ubuntu.com/ubuntu/ \
	  --mirror-binary http://archive.ubuntu.com/ubuntu/ \
	  --bootloader grub \
	  --bootappend-live 'boot=live components username=toubkal locales=fr_FR.UTF-8 keyboard-layouts=fr' \
	  --iso-application 'Toubkal OS Atlas' \
	  --iso-publisher 'Toubkal OS project' \
	  --iso-volume 'TOUBKAL_OS'
	@cd build && lb build
	@test -f build/live-image-amd64.hybrid.iso || { echo 'ISO attendue introuvable ; consulter les journaux live-build.' >&2; exit 1; }
	@cp build/live-image-amd64.hybrid.iso '$(ISO)'

smoke:
	@echo 'Le test de démarrage BIOS/UEFI n’est pas encore implémenté ; aucune validation QEMU effectuée.' >&2
	@exit 2

manifest:
	@test -f '$(ISO)' || { echo 'ISO introuvable : $(ISO)' >&2; exit 1; }
	@mkdir -p "$$(dirname '$(ISO)')"
	@sha256sum '$(ISO)' > '$(ISO).sha256'
	@{ printf 'commit='; git rev-parse HEAD; printf 'version=%s\n' '$(VERSION)'; printf 'iso='; basename '$(ISO)'; } > '$(ISO).manifest'
	@cat '$(ISO).sha256' '$(ISO).manifest'

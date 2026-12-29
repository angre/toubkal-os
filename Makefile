BASE_ISO ?= https://github.com/angre/toubkal-os/releases/download/v1.0/Toubkal-OS-V3-Fixed.iso
OUTPUT ?= $(CURDIR)/ToubkalOS-1.0-Atlas.iso

.PHONY: all build validate clean

all: build

validate:
	./scripts/validate-theme.sh

build:
	BASE_ISO="$(BASE_ISO)" OUTPUT="$(OUTPUT)" ./scripts/rebuild-iso.sh

clean:
	rm -rf "$(CURDIR)/.build/toubkalos" "$(OUTPUT)" "$(OUTPUT).sha256"

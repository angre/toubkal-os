.PHONY: all setup build clean

all: setup build

setup:
	@echo "Setting up live-build configuration..."
	lb config --distribution noble --architectures amd64 --binary-images iso --bootloaders grub-efi,grub-pc

build:
	@echo "Building Toubkal OS ISO..."
	sudo lb build

clean:
	@echo "Cleaning live-build environment..."
	sudo lb clean --purge

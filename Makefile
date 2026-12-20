.PHONY: all setup build clean

all: setup build

setup:
	@echo "Setting up live-build configuration..."
	lb config

build:
	@echo "Building Toubkal OS ISO..."
	sudo lb build

clean:
	@echo "Cleaning live-build environment..."
	sudo lb clean --purge

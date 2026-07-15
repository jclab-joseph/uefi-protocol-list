TARGET      := x86_64-unknown-uefi
BIN         := uefi-protocol-lister
CARGO       := cargo

DEBUG_EFI   := target/$(TARGET)/debug/$(BIN).efi
RELEASE_EFI := target/$(TARGET)/release/$(BIN).efi

# --- `make run` settings (QEMU + OVMF) ---------------------------------------
# Single combined OVMF firmware image, loaded via -bios.
OVMF        ?= /usr/share/ovmf/OVMF.fd
ESP_IMG     := target/esp.img
# Which .efi to boot; override with `make run EFI=$(RELEASE_EFI)`.
EFI         ?= $(DEBUG_EFI)

.PHONY: all build release clean run load_sample

all: build

## Debug build -> $(DEBUG_EFI)
build:
	$(CARGO) build --target $(TARGET)

## Optimized build -> $(RELEASE_EFI)
release:
	$(CARGO) build --release --target $(TARGET)

## Remove all build artifacts
clean:
	$(CARGO) clean

## Boot the app in QEMU as the removable-media default loader (BOOTX64.EFI).
## Needs: qemu-system-x86_64, OVMF firmware, and mtools (mformat/mmd/mcopy).
## A virtio-rng device is attached so EFI_RNG_PROTOCOL is present to probe.
run: build
	dd if=/dev/zero of=$(ESP_IMG) bs=1M count=48 status=none
	mformat -i $(ESP_IMG) -F ::
	mmd -i $(ESP_IMG) ::/EFI ::/EFI/BOOT
	mcopy -i $(ESP_IMG) $(EFI) ::/EFI/BOOT/BOOTX64.EFI
	qemu-system-x86_64 -nographic \
	    -bios $(OVMF) \
	    -drive format=raw,file=$(ESP_IMG) \
	    -device virtio-rng-pci \
	    -net none

## Parse a captured sample dir and add/update its row in RESULT.md.
## Usage: make load_sample SAMPLE=samples/260715-01
load_sample:
	@test -n "$(SAMPLE)" || { \
	    echo "usage: make load_sample SAMPLE=samples/<name>"; exit 1; }
	@bash scripts/load_sample.sh "$(SAMPLE)"

# Cross-builds PrimeCrack.dylib (arm64 iOS) on Linux or macOS.
#
# No Apple SDK is needed: sdk/ carries the ABI declarations, and everything is
# linked with -undefined dynamic_lookup so Foundation/UIKit resolve from the
# device at load time. On macOS, override LLD= to use the system linker.

ifeq ($(origin CC),default)
CC := clang
endif
TARGET  ?= arm64-apple-ios13.0
BUILD   := build
DYLIB   := $(BUILD)/PrimeCrack.dylib
LLD     ?= -fuse-ld=lld
CLANG_INC ?= $(shell $(CC) -print-resource-dir)/include

CFLAGS := -target $(TARGET) \
          -ffreestanding -nostdinc \
          -isystem sdk -isystem $(CLANG_INC) \
          -fobjc-arc -fblocks -O2 \
          -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations \
          -dynamiclib -nostdlib -undefined dynamic_lookup $(LLD) \
          -install_name @executable_path/Frameworks/PrimeCrack.dylib

.PHONY: all dylib selftest package clean check

all: dylib

dylib: $(DYLIB)

$(DYLIB): src/PrimeCrack.m $(wildcard sdk/*/*.h sdk/*.h)
	@mkdir -p $(BUILD)
	$(CC) $(CFLAGS) -o $@ $<
	@echo "built $@"

check: $(DYLIB)
	python3 tools/check_dylib.py $(DYLIB)

selftest: $(DYLIB)
	python3 tools/selftest.py --dylib $(DYLIB)

# Usage: make package IPA=/path/to/base.ipa
package: $(DYLIB)
	@test -n "$(IPA)" || { echo "usage: make package IPA=/path/to/base.ipa"; exit 2; }
	python3 tools/inject.py --ipa "$(IPA)" --dylib $(DYLIB) --out $(BUILD)/PrimeCrack.ipa

clean:
	rm -rf $(BUILD)

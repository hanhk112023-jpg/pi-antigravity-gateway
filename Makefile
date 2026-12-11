SDK    ?= $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG  ?= xcrun --sdk iphoneos clang
ARCH   ?= arm64
MINIOS ?= 13.0

BUILD  := build
DYLIB  := $(BUILD)/PrimeCrack.dylib

CFLAGS := -arch $(ARCH) \
          -miphoneos-version-min=$(MINIOS) \
          -isysroot $(SDK) \
          -O2 -fobjc-arc -fmodules \
          -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations \
          -dynamiclib \
          -framework Foundation -framework UIKit \
          -install_name @executable_path/Frameworks/PrimeCrack.dylib

.PHONY: all dylib selftest package clean

all: dylib

dylib: $(DYLIB)

$(DYLIB): src/PrimeCrack.m
	@mkdir -p $(BUILD)
	$(CLANG) $(CFLAGS) -o $@ $<
	@codesign -f -s - $@ 2>/dev/null || ldid -S $@ 2>/dev/null || echo "warn: unsigned dylib"
	@echo "built $@"

selftest: $(DYLIB)
	python3 tools/selftest.py --dylib $(DYLIB)

# Usage: make package IPA=/path/to/base.ipa
package: $(DYLIB)
	@test -n "$(IPA)" || { echo "usage: make package IPA=/path/to/base.ipa"; exit 2; }
	python3 tools/inject.py --ipa "$(IPA)" --dylib $(DYLIB) --out $(BUILD)/PrimeCrack.ipa

clean:
	rm -rf $(BUILD)

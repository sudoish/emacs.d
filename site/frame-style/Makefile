EMACS_INCLUDE_DIR ?= /Applications/Emacs.app/Contents/Resources/include

frame-style-module.dylib: frame-style.m
	clang -dynamiclib -fobjc-arc -O2 -Wall -I$(EMACS_INCLUDE_DIR) \
		-framework Cocoa -framework QuartzCore -o $@ $<

clean:
	rm -f frame-style-module.dylib

.PHONY: clean

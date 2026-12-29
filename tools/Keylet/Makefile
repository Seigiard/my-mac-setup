APP = build/Keylet.app
BIN = $(APP)/Contents/MacOS/Keylet
SOURCES = App.swift Devices.swift Keyboard.swift Monitor.swift SettingsView.swift main.swift
SWIFT = xcrun swiftc -target $(shell uname -m)-apple-macosx13.0 -warnings-as-errors

.PHONY: all test install
all: $(BIN)
	codesign --verify --strict $(APP)

OXIPNG ?= $(firstword $(shell command -v oxipng) $(wildcard /Applications/ImageOptim.app/Contents/Frameworks/ImageOptimGPL.framework/Resources/oxipng))

build/Keylet.icns: Icon.swift Makefile
	mkdir -p build
	OXIPNG="$(OXIPNG)" xcrun swift Icon.swift

$(BIN): $(SOURCES) Info.plist Makefile build/Keylet.icns
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp build/Keylet.icns $(APP)/Contents/Resources/
	plutil -lint Info.plist
	cp Info.plist $(APP)/Contents/
	$(SWIFT) -O -whole-module-optimization $(SOURCES) -o $(BIN)
	codesign --force --sign - $(APP)

test: all
	$(SWIFT) Keyboard.swift Devices.swift Tests/main.swift -o build/check
	build/check
	$(BIN) --check

install: all
	mkdir -p "$(HOME)/Applications"
	ditto $(APP) "$(HOME)/Applications/Keylet.app"
	codesign --verify --strict "$(HOME)/Applications/Keylet.app"

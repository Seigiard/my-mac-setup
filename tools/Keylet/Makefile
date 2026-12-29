APP = build/Keylet.app
BIN = $(APP)/Contents/MacOS/Keylet
SOURCES = App.swift Devices.swift Keyboard.swift Monitor.swift main.swift
SWIFT = xcrun swiftc -target $(shell uname -m)-apple-macosx13.0 -warnings-as-errors

.PHONY: all test install
all: $(BIN)
	codesign --verify --strict $(APP)

build/Keylet.icns: Icon.swift
	mkdir -p build/Keylet.iconset
	xcrun swift Icon.swift
	iconutil -c icns build/Keylet.iconset

$(BIN): $(SOURCES) Info.plist Makefile build/Keylet.icns
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp build/Keylet.icns $(APP)/Contents/Resources/
	plutil -lint Info.plist
	cp Info.plist $(APP)/Contents/
	$(SWIFT) -O -whole-module-optimization $(SOURCES) -o $(BIN)
	codesign --force --sign - $(APP)

test: all
	$(SWIFT) Keyboard.swift Tests/main.swift -o build/check
	build/check
	$(BIN) --check

install: all
	mkdir -p "$(HOME)/Applications"
	ditto $(APP) "$(HOME)/Applications/Keylet.app"
	codesign --verify --strict "$(HOME)/Applications/Keylet.app"

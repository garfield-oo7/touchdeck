# TouchDeck build. `make run` builds the .app, signs it and (re)launches it.
#
# SIGN_ID defaults to ad-hoc ("-"). Every ad-hoc rebuild has a new code hash, so
# macOS forgets the Accessibility / Input Monitoring grants. Pass the name of a
# self-signed code-signing certificate to keep grants across rebuilds:
#   make run SIGN_ID="TouchDeck Dev"

CONFIG   ?= release
SIGN_ID  ?= -
BUNDLE_ID = com.garfield.touchdeck
APP       = build/TouchDeck.app
BIN       = $(shell swift build -c $(CONFIG) --show-bin-path)/TouchDeck

.PHONY: all build app run stop test snapshot clean

all: app

build:
	swift build -c $(CONFIG)

app: build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp $(BIN) $(APP)/Contents/MacOS/TouchDeck
	codesign --force --sign "$(SIGN_ID)" --identifier $(BUNDLE_ID) $(APP)
	@codesign -dv $(APP) 2>&1 | grep -E 'Identifier|Signature' || true

stop:
	-pkill -x TouchDeck

run: app stop
	open $(APP)

test:
	swift test

# Render the deck view with fake touches to build/snapshot.png (needs no permissions).
snapshot: build
	mkdir -p build
	$(BIN) --snapshot build/snapshot.png

clean:
	rm -rf build .build

# Shortcuts for the scripts in scripts/. See README.md.

.PHONY: install run debug uninstall cert test snapshot logs clean

install run:
	scripts/install.sh

debug:
	scripts/install.sh --debug

uninstall:
	scripts/uninstall.sh

cert:
	scripts/make-dev-cert.sh

test:
	swift test

# Draw the deck with fake touches to build/snapshot.png (needs no permissions).
snapshot:
	swift build -c release --product TouchDeck
	mkdir -p build
	$$(swift build -c release --show-bin-path)/TouchDeck --snapshot build/snapshot.png

logs:
	/usr/bin/log stream --info --predicate 'subsystem == "com.garfield.touchdeck"'

clean:
	rm -rf build .build

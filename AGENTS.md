# TouchDeck for coding agents

TouchDeck turns a MacBook trackpad into a deck of buttons. The person taps Control, a panel appears, and each finger on the trackpad lands on a button.
It shows a pad of buttons for the app in front, or for the site in front in a browser. Pads are plain text files, so you can set it up for someone by writing them.

## Customize an installed deck

Follow the [pad customization guide](docs/customize-with-agent.md) for both the first setup and later requests. It covers how to choose the file, preserve existing buttons, translate a request into actions, and verify the result. The installer also puts this guide at `~/Applications/TouchDeck.app/Contents/Resources/customize-with-agent.md`.

## Install for a new user

If TouchDeck is already installed, go straight to the customization guide. For a new installation:

1. Check that the person has a Mac with a trackpad and the Xcode command line tools (`swift --version` works).
2. Before installing, ask the person to read `scripts/make-dev-cert.sh` and run it themselves. It creates a self-signed "TouchDeck Dev" certificate in their login keychain and asks for their Mac password. Without a local signing certificate, the installer signs ad-hoc and each rebuild needs a fresh Accessibility grant.
3. Run `scripts/install.sh`. It builds TouchDeck, installs it to `~/Applications/TouchDeck.app`, and launches it.
4. The setup window asks for **Accessibility**. Only the person can grant it in System Settings. Wait for them to confirm before trying the deck.

The default Dev pad includes the owner's T3 launchers. When setting up a new user's Dev pad, replace those launchers with the apps and destinations they use. The T3 and YouTube pads appear only in matching contexts. See the [pad format and defaults](README.md#customize).

## Changing the code

```sh
swift build && swift test
swift run TouchDeck --snapshot out.png --screen youtube   # draw a screen with fake touches (controls, dev, t3, youtube, numpad, browser, keynote, mail, powerpoint, preview)
```

`Sources/TouchDeckCore` is the pure logic, with tests in `Tests/TouchDeckCoreTests`. It covers layout, gestures, the pad format, and which screens show for which app or page. `Sources/TouchDeck` is the app, including the trackpad, the overlay, actions, and reading the browser's address field. Put new logic in Core with a test. Keep the app side thin. See [Development](README.md#development) for more commands.

# TouchDeck for coding agents

TouchDeck turns a MacBook trackpad into a deck of buttons. The person taps Control (or the trigger key they chose), a panel appears, and each finger on the trackpad lands on a button.
It shows a pad of buttons for the app in front, or for the site in front in a browser. Pads are plain text files, so you can set it up for someone by writing them.

## Install TouchDeck for someone

Run these steps for the person in their logged-in Mac account. TouchDeck needs macOS 14 or later (`sw_vers -productVersion`) and a trackpad. T3 Code and Murmur are optional.

1. Look for `~/Applications/TouchDeck.app`. If the app is already installed, run `open "$HOME/Applications/TouchDeck.app"` and verify it below. For an explicit update or reinstall, continue with the build.
2. Check `swift --version` for Swift 5.9 or later. If Apple's Command Line Tools are missing, run `xcode-select --install` and ask the person to approve the macOS installer. Resume after `swift --version` works. If the selected tools are too old, update them before building.
3. Use the current TouchDeck checkout. If you only have a URL, clone that repository using the person's GitHub access, then change into the checkout.
4. Run the installer from the repo root.

   ```sh
   scripts/install.sh </dev/null
   ```

   It builds the release app, signs it, installs it to `~/Applications/TouchDeck.app`, and launches it. Redirecting stdin skips the optional certificate-creation prompt. The installer uses an existing signing identity if available and otherwise signs ad hoc. An ad-hoc rebuild can require a fresh Accessibility grant. If the person wants a stable identity for rebuilds, have them read and run `scripts/make-dev-cert.sh` themselves before installation. They enter any keychain password on their Mac.

### Verify the installation

Run the checks from the installed bundle. The screen preview exits on its own. The menu bar app should still have a process ID afterward.

```sh
app="$HOME/Applications/TouchDeck.app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/TouchDeck" --screens com.apple.finder
pgrep -x -u "$(id -u)" TouchDeck
```

The preview should list the Controls and Dev tabs. If the process is missing, run `open "$app"` and check again. On first launch, ask the person to enable **TouchDeck** in **System Settings → Privacy & Security → Accessibility**. In **TouchDeck Setup**, have them touch the trackpad, click **Done**, then hold Control, or the trigger key they chose, to confirm the deck appears. If the Accessibility toggle is on but Setup still waits, use **Relaunch TouchDeck** in that window. Until the person confirms the gesture, report which checks passed and that the gesture check is pending.

## Customize an installed deck

Follow the [pad customization guide](docs/customize-with-agent.md) when the person asks to set up or change buttons. It covers how to choose the file, preserve existing buttons, translate a request into actions, and verify the result. The installer also puts this guide at `~/Applications/TouchDeck.app/Contents/Resources/customize-with-agent.md`.

The default Dev pad is a general launcher (Finder, Terminal, Settings, Notes, Screenshot, Lock). When setting up someone's Dev pad, put the apps and destinations they use in their `DevPad.txt`. The T3 and YouTube pads appear only in matching contexts. See the [pad format and defaults](README.md#customize).

Customizing a deck changes only that person's Mac account. Pads are files in `~/Library/Application Support/TouchDeck/`. The trigger key and the other menu settings are that account's preferences for the installed app. Do not edit this checkout, the shipped defaults in `Sources/`, or the app bundle to customize the deck for one person, and do not commit such a change. To change the key that opens the deck, follow [Change the key that opens the deck](docs/customize-with-agent.md#change-the-key-that-opens-the-deck).

## Changing the code

```sh
swift build && swift test
swift run TouchDeck --snapshot out.png --screen youtube   # draw a screen with fake touches (controls, dev, t3, youtube, numpad, browser, keynote, mail, powerpoint, preview)
```

`Sources/TouchDeckCore` is the pure logic, with tests in `Tests/TouchDeckCoreTests`. It covers layout, gestures, the pad format, and which screens show for which app or page. `Sources/TouchDeck` is the app, including the trackpad, the overlay, actions, and reading the browser's address field. Put new logic in Core with a test. Keep the app side thin. See [Development](README.md#development) for more commands.

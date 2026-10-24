# touchdeck

Hold **Control**, or just tap it, and your MacBook trackpad turns into a control deck. A translucent overlay appears with:

- **Sliders** (left ~40% of the trackpad): brightness, output volume, and mic input sensitivity. Your finger's vertical position sets the value directly: bottom is 0%, top is 100%.
- **Numpad** (right side of the trackpad): lift your finger inside a cell to type that key into the frontmost app. Rest a finger on **⌫** to keep deleting, like holding the key down. It uses your Key repeat and Delay until repeat settings from System Settings → Keyboard.

```
 ☀   🔊   🎤  │  7 8 9 ⌫
 ▮   ▮   ▮   │  4 5 6 ⌫
 ▮   ▮   ▮   │  1 2 3 ⏎
 ▮   ▮   ▮   │  0 0 . ⏎
```

**Switching audio devices:** the volume and mic sliders show their device under the icon, for example *EarPods* or *MacBook*. Tap that icon zone at the bottom of the slider to switch the system output (or input) to the next device. It cycles through every real device, skipping virtual and aggregate ones. Dragging a slider down into the zone just takes it to 0%; only a tap that starts in the zone switches devices. The menu-bar item also has **Microphone** and **Output** submenus that list every device, virtual ones included.

**Mic slider and Murmur:** if [Murmur](https://github.com/garfield-oo7/murmur) (the dictation app) is running, the mic slider controls the input volume of the mic Murmur records from, which isn't necessarily the system input. For example, Murmur may use wired EarPods while the system input is the MacBook mic. The label under the slider names that mic and follows Murmur when it switches. The icon turns red while Murmur is listening.
- Tapping the mic zone still switches the **system** input. If Murmur's microphone setting is *System default*, Murmur follows, and so does the slider. Otherwise the deck notes it, e.g. "System mic: MacBook · Murmur stays on EarPods".
- If Murmur isn't running, hasn't answered yet, or reports a mic that isn't connected, the slider controls the system default input as before.
- The **Microphone** menu says which mic the slider controls.
- TouchDeck never changes a mic's input volume by itself. Only dragging the slider, or **Microphone → Reset Slider Mic to 52%**, does. 52% is the default sensitivity TouchDeck uses wherever it needs one.
- How it works: Murmur posts the distributed notification `io.github.garfield-oo7.Murmur.status` (userInfo: `state`, `microphoneName`, `microphoneUID`, `microphoneSetting`, `version`) whenever something changes. TouchDeck posts `io.github.garfield-oo7.Murmur.requestStatus` at launch, and again when Murmur starts, to get the current value. It matches `microphoneUID` to a CoreAudio device's `kAudioDevicePropertyDeviceUID`. No permissions are involved.

**Two ways to open it:**
- **Hold** Control: the deck shows after 200 ms and closes when you let go.
- **Tap** Control (press and release it on its own, quicker than 200 ms): the deck opens and stays open, with "Tap ⌃ to close" at the top. Tap Control again to close it. Pressing any other key also closes it, and the key goes through as usual. You can turn tapping off in the menu: **Tap Control to Toggle Deck**.

![deck snapshot](docs/snapshot.png)

## Panels: Numpad and Dev pad

The right side has a tab strip at the top: **Dev** (the default) and **Numpad**. Tap a tab to switch. TouchDeck remembers the last one.

The **Dev pad** is a launcher. Lift a finger on a cell to open it, and the deck closes so you land in that app:

| Cell | Icon | Opens |
|---|---|---|
| T3 | T3 Code's app icon | both T3 Code instances in Safari: this Mac (`http://localhost:3773/`), then the Linux dev box (`lostcase` on Tailscale, `http://100.70.46.2:3773/`) |
| Cursor | Cursor's app icon | Cursor |
| Claude | Claude's app icon | Claude |
| Terminal | Terminal's app icon | Terminal |

For Safari steps, if a tab already shows that address (any page under it), TouchDeck switches to that tab instead of opening another. The first time, macOS asks whether TouchDeck may control Safari. If you say no, it just opens a new tab.

![dev pad snapshot](docs/snapshot-dev.png)

**Edit it:** menu bar → **Edit Dev Pad…** opens `~/Library/Application Support/TouchDeck/DevPad.txt` (created from the default the first time). Changes apply the next time the deck opens. One cell per line, up to 16. The grid adapts to the number of cells: 2 per row for up to 4, 3 for up to 9, else 4.

```
# label  | icon           | action
T3       | @app:T3 Code (Nightly) | safari http://localhost:3773/ ; safari http://100.70.46.2:3773/
Cursor   | @app           | app Cursor
SSH Box  | terminal.fill  | shell open -na Ghostty --args -e ssh lostcase
```

The icon is an [SF Symbols](https://developer.apple.com/sf-symbols/) name, `@app` for the icon of the app the cell opens, `@app:NAME` for another app's icon, or `-` for none.

Actions: `safari URL` (switch to or open a tab), `url URL` (default browser), `app NAME` (app name, bundle id or path), `shell COMMAND` (runs in the background with zsh). Join several with `;` to run them in order, as the T3 cell does. A `;` only splits where an action name and its argument follow, so semicolons inside a URL or shell command are kept. Lines that don't parse are skipped and logged.

## Install

Requires macOS 14+, Apple silicon, and the Swift toolchain (Xcode or the Command Line Tools). No Xcode project is needed.

```sh
git clone git@github.com:garfield-oo7/touchdeck.git && cd touchdeck
scripts/install.sh
```

This builds a release binary with SwiftPM, wraps it in `TouchDeck.app`, signs it, installs it to `~/Applications/TouchDeck.app`, and launches it. Run it again to update. Options: `--debug`, `--no-open`.

TouchDeck lives in the menu bar (slider icon, or a warning triangle while it is waiting for permissions). It opens at login (toggle **Open at Login** in its menu), and only one copy runs at a time.

### Signing, and why permissions survive updates

macOS ties privacy permissions to the app's code signature. An ad-hoc signature changes with every build, so grants would silently stop working after each rebuild, even though System Settings still shows them as on. So the install script signs every build with one local certificate. It uses `$TOUCHDECK_SIGN_IDENTITY` if set, otherwise **"TouchDeck Dev"** if you have it, otherwise an existing **"Murmur Dev"** identity (from the Murmur project). If none exists, it offers to create "TouchDeck Dev" (`scripts/make-dev-cert.sh`, which asks for your Mac password once). Without a certificate it signs ad-hoc, and you have to re-grant after every update.

The script also remembers the signature it last installed. If that changes (for example, ad-hoc → certificate, or Murmur Dev → TouchDeck Dev), it clears TouchDeck's stale Accessibility record so the app can ask again.

## Uninstall

```sh
scripts/uninstall.sh                # asks first; --yes to skip the question
scripts/uninstall.sh --keep-panels  # keep your Dev pad file
```

It quits TouchDeck, removes the login item, the app, its settings, your Dev pad file, and its privacy permissions. It prints how to delete the "TouchDeck Dev" certificate if you want that gone too.

## Permissions

On first launch a **setup window** shows the permission with a button to grant it and ticks it off once it's granted. It also has a live **Trackpad** check that ticks when a touch arrives. Reopen it any time from the menu (**Setup…**).

| Permission | Why |
|---|---|
| **Accessibility** (newer macOS calls the list *Device Control and Data Access*) | The active event tap that watches Control and other keys (so a Ctrl-shortcut always cancels the deck), and blocks trackpad clicks and scrolls while the deck is up. Also needed to post the numpad keystrokes. |

**Automation → Safari** is asked for the first time you tap a Safari cell on the Dev pad, so it can switch to an open tab. It's optional.

TouchDeck does not need **Input Monitoring**: key events are covered by the Accessibility grant (on macOS 27 the app gets no Input Monitoring row at all). Trackpad touches arrive without any permission.

If TouchDeck isn't in the Accessibility list, click **+** under the list, press **⌘⇧G**, enter `~/Applications/TouchDeck.app`, click **Open**, and turn it on.

The app retries the event tap every 2 s after you grant Accessibility. If something still doesn't work, click **Relaunch TouchDeck** in the setup window. To reset by hand: `tccutil reset Accessibility com.garfield.touchdeck`.

## Development

```sh
swift build                 # debug build
swift test                  # unit tests: geometry, typing guard, touch tracking, device helpers
swift run TouchDeck --snapshot build/snapshot.png         # render the deck with fake touches (no permissions needed)
swift run TouchDeck --snapshot build/snapshot-dev.png --dev   # the same with the Dev pad

# Live logs, including every typing-guard state change
/usr/bin/log stream --info --predicate 'subsystem == "com.garfield.touchdeck"'
scripts/install.sh --debug  # run the real app (permissions need the signed, installed bundle)

~/Applications/TouchDeck.app/Contents/MacOS/TouchDeck --help
~/Applications/TouchDeck.app/Contents/MacOS/TouchDeck --list-audio   # audio devices: short name, volume, UID
~/Applications/Murmur.app/Contents/MacOS/Murmur --status              # what Murmur reports (compare the UID)
```

## Typing guard

The overlay must never get in the way of normal typing:

- It appears only after Control has been held **alone** for 200 ms, or after a quick tap of Control alone (if **Tap Control to Toggle Deck** is on).
- Pressing any other key while Control is held (Ctrl-C, Ctrl-A, …) cancels it or dismisses it, and the shortcut goes through as usual. That hold stays cancelled until Control is released.
- Control combined with Shift, Option, Command, or Fn is ignored.
- A click or scroll before the deck appears cancels it, so Ctrl-click still opens context menus. Moving the pointer doesn't cancel it.
- While secure input is on (password fields), the deck doesn't appear, because the tap can't see key presses then.
- The overlay is a non-activating, click-through panel that never takes focus, so typed digits land in the app you're using.
- Synthesized keystrokes have every modifier flag cleared (so the app gets `5`, not Ctrl-5) and are tagged so the event tap ignores them. They are posted at the session level (`KeySender.send`). If an app still receives Ctrl-5, try `.cghidEventTap` there.

While the deck is up, the cursor is frozen and mouse moves, clicks, scrolls, and trackpad gestures are swallowed. This applies to every pointing device, not just the trackpad.

## Layout of the code

| Path | What |
|---|---|
| `Sources/CTouch` | C target: MultitouchSupport and DisplayServices declarations, CoreAudio volume helpers. Links `-F/System/Library/PrivateFrameworks`. |
| `Sources/TouchDeckCore` | Pure logic with no AppKit: the `Control` protocol, the `Panel` model and `NumpadPanel`, `DeckLayout` (trackpad geometry), `TypingGuard` (state machine), `TouchTracker` (fingers → slider/key events), `MurmurStatus` and `MicTarget` (which mic the slider controls), `CellAction` and `ConfigPanel` (Dev pad file format). |
| `Sources/TouchDeck` | The app: event tap, overlay, multitouch bridge, concrete controls, Murmur link, panel store and action runner, key sender, menu, setup window, permissions, login item, command-line options. |
| `Tests/TouchDeckCoreTests` | XCTest for the core. |
| `Resources/` | `Info.plist`, `TouchDeck.entitlements` (Apple Events, for Safari tabs) |
| `scripts/` | `install.sh`, `uninstall.sh`, `make-dev-cert.sh` |
| `probes/` | The original feasibility probes. |

To change the third slider (for example, to trackpad tracking speed), write a class conforming to `Control` (`name`, `icon`, `get`, `set`, and optionally `detail`, `canCycle`, `cycle` for the icon-zone button, `isLive` for the red tint) and swap it into `DeckController.controls`. To add a panel, conform to `Panel` with a grid of `PanelCell`s (each with a `CellAction`: key, safari, url, app or shell) and add it to `PanelStore.panels`. A `ConfigPanel` is built from a text file like the Dev pad's.

## Feasibility probes

Checked on macOS 27 (arm64):

| Probe | API | Result |
|---|---|---|
| `mt.c` | MultitouchSupport (private): absolute finger x/y | ✅ normalized 0–1 positions, 96-byte finger struct |
| `av.c` | DisplayServices brightness, CoreAudio output volume + mic input gain | ✅ get and set all work |

```sh
clang probes/mt.c -o probes/mt -F/System/Library/PrivateFrameworks -framework MultitouchSupport -framework CoreFoundation && ./probes/mt
```

## Known limitations

- Brightness only controls the built-in display.
- Pointer events from external mice are also blocked while the deck is up.
- Pinch, rotate, and swipe gestures may still reach the frontmost app while the deck is up. The tap is at HID level, where those gesture events may not exist yet.
- Slider values are read when the deck opens. Changes made elsewhere while it is open aren't shown.

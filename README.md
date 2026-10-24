# touchdeck

Hold **Control** and your MacBook trackpad turns into a control deck. A translucent overlay appears with:

- **Sliders** (left ~40% of the trackpad): brightness, output volume, and mic input sensitivity. Your finger's vertical position sets the value directly: bottom is 0%, top is 100%.
- **Numpad** (right side of the trackpad): lift your finger inside a cell to type that key into the frontmost app.

```
 ☀   🔊   🎤  │  7 8 9 ⌫
 ▮   ▮   ▮   │  4 5 6 ⌫
 ▮   ▮   ▮   │  1 2 3 ⏎
 ▮   ▮   ▮   │  0 0 . ⏎
```

**Switching audio devices:** the volume and mic sliders show the active device under their icon, for example *AirPods Pro* or *MacBook*. Tap that icon zone at the bottom of the slider to switch to the next device. It cycles through every real input (or output) device, skipping virtual and aggregate ones. Dragging a slider down into the zone just takes it to 0%; only a tap that starts in the zone switches devices. The menu-bar item also has **Microphone** and **Output** submenus that list every device, virtual ones included.

Let go of Control to dismiss it. The panels are meant to be swapped out, so the numpad is only the first one.

![deck snapshot](docs/snapshot.png)

## Build and run

Requires macOS 14+ and the Swift toolchain (Xcode or Command Line Tools). No Xcode project is needed.

```sh
make run        # build release, assemble build/TouchDeck.app, ad-hoc sign, (re)launch
make test       # unit tests for geometry, typing guard, and touch tracking
make snapshot   # render the deck with fake touches to build/snapshot.png
make stop       # quit a running copy
.build/out/Products/Release/TouchDeck --list-audio   # show audio devices and their short names
```

TouchDeck lives in the menu bar (slider icon, or a warning triangle while it is waiting for permissions). The menu shows its status, whether each permission is granted, shortcuts to the matching System Settings pages, and Quit.

## Permissions

On first launch TouchDeck asks for:

| Permission | Why |
|---|---|
| **Accessibility** | The active event tap that watches Control, lets Ctrl-shortcuts through, and blocks trackpad clicks and scrolls while the deck is up. Also needed to post the numpad keystrokes. |
| **Input Monitoring** | Most likely needed for MultitouchSupport to deliver touch frames to the app. If the deck appears but ignores your fingers, check this one. |

Grant both in **System Settings → Privacy & Security**, then quit and relaunch TouchDeck. The app retries the event tap every 2 s, but a relaunch is the reliable path.

> **Ad-hoc rebuilds reset the grants.** `make` signs the app ad-hoc (`codesign --sign -`), and macOS ties TCC grants to the code hash, which changes on every build. After a rebuild, TouchDeck may show as granted in System Settings and still not work. Remove it from both lists with the `−` button, relaunch, and grant again. To keep grants across rebuilds, create a self-signed code-signing certificate in Keychain Access (Certificate Assistant → Create a Certificate…, type *Code Signing*) and build with `make run SIGN_ID="Your Cert Name"`. To reset from the terminal: `tccutil reset Accessibility com.garfield.touchdeck; tccutil reset ListenEvent com.garfield.touchdeck`.

## Typing guard

The overlay must never get in the way of normal typing:

- It appears only after Control has been held **alone** for 200 ms.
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
| `Sources/TouchDeckCore` | Pure logic with no AppKit: the `Control` protocol, the `Panel` model and `NumpadPanel`, `DeckLayout` (trackpad geometry), `TypingGuard` (state machine), `TouchTracker` (fingers → slider/key events). |
| `Sources/TouchDeck` | The app: event tap, overlay, multitouch bridge, concrete controls, key sender, menu. |
| `Tests/TouchDeckCoreTests` | XCTest for the core. |
| `probes/` | The original feasibility probes. |

To change the third slider (for example, to trackpad tracking speed), write a class conforming to `Control` (`name`, `icon`, `get`, `set`, and optionally `detail`, `canCycle`, `cycle` for the icon-zone button) and swap it into `DeckController.controls`. To add a panel, conform to `Panel` with a grid of `PanelCell`s.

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

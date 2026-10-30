# TouchDeck

Turn your MacBook trackpad into a control deck. Tap or hold **Control** and a glass panel appears. Your fingers on the trackpad map straight onto it.

| Controls (opens first) | Dev | Numpad |
|---|---|---|
| ![Controls](docs/controls.png) | ![Dev](docs/dev.png) | ![Numpad](docs/numpad.png) |

## Using it

- **Open:** tap Control (it stays open) or hold it (it closes when you let go).
- **Close:** tap Control again or press Escape (or let go of Control, if you held it). Other keys go to your app as usual and leave the deck open.
- **Switch screens:** swipe two fingers right to go to the screen on the right (left for the one on the left), or tap a name in the strip at the top.
- **Controls:**
  - Slide one finger up or down a column to set brightness, volume or mic level. Sliders only follow a single finger, so a two-finger swipe across them leaves them alone.
  - **Switch mic** and **Switch speakers** show the mic and output in use; tap one to switch to the next. Tapping the device name under a slider does the same. iPhone (Continuity) mics and virtual devices are skipped; the menu bar lists them all.
  - **Mute mic** and **Mute speakers** mute or unmute the slider's mic and the output. While muted, the button reads **Unmute** and the slider icon is crossed out.
- **Dev:** tap **T3** to open T3 Code on the Mac and on the dev box in Safari, or tap **Cursor**, **Claude** or **Terminal** to open that app. The deck closes afterwards.
- **Numpad:** lift your finger on a key to type it. Rest on **⌫** to keep deleting.

Ctrl-shortcuts (Ctrl-C, Ctrl-click, …) keep working: they never open the deck. While the deck is up, the cursor stays still and clicks are ignored.

## Install

```sh
scripts/install.sh          # build, sign, install to ~/Applications, launch
scripts/uninstall.sh        # remove it (add --keep-panels to keep your Dev pad)
```

On first launch, grant **Accessibility** in the setup window. That's the only permission. Safari asks once whether TouchDeck may control it, so T3 can reuse open tabs.

TouchDeck opens at login (toggle it in the menu bar), and its menu has settings and device pickers.

The install script signs with a local certificate ("TouchDeck Dev", or your existing "Murmur Dev"), so permissions survive rebuilds. Without one, you have to grant Accessibility again after each install.

## Customize the Dev pad

Menu bar → **Edit Dev Pad…** opens a text file. One button per line:

```
# label  | icon                   | action
T3       | @app:T3 Code (Nightly) | safari http://localhost:3773/ ; safari http://100.70.46.2:3773/
Cursor   | @app                   | app Cursor
SSH Box  | terminal.fill          | shell open -na Ghostty --args -e ssh lostcase
```

- **Actions:** `safari URL` (reuses an open tab), `url URL`, `app NAME`, `shell COMMAND`, `shortcut NAME` (runs a [Shortcuts](https://support.apple.com/guide/shortcuts-mac/welcome/mac) shortcut, e.g. one that toggles a Focus), `type TEXT`, `send TEXT` (types it, then Return), `keys SHORTCUT` (`cmd+shift+m`, `esc`). Join several with `;`. `shell` takes the rest of the line, semicolons included, so put it last.
- **Icons:** an [SF Symbol](https://developer.apple.com/sf-symbols/) name, `@app` (the app's own icon), `@app:NAME`, or `-` for none.
- The next time the deck opens, it uses the new file. If a line can't be read, the Dev screen says which one at the top. When an action fails (no such app, a shortcut errors), the deck stays open and says why.
- `shortcut` buttons keep the deck open; app and URL buttons close it.

## Murmur

If [Murmur](https://github.com/garfield-oo7/murmur) is running, the mic slider controls the mic Murmur records from, which isn't always the system input. The icon turns red while Murmur listens. TouchDeck never changes a mic level unless you drag the slider or choose **Microphone → Reset Slider Mic to 52%** in the menu bar.

## Development

```sh
swift build && swift test
swift run TouchDeck --snapshot out.png --screen controls   # draw a screen, no permissions needed
/usr/bin/log stream --info --predicate 'subsystem == "com.garfield.touchdeck"'   # live logs
```

`Sources/TouchDeckCore` holds the pure, tested logic: layout, gestures, typing guard, Dev pad format and Murmur matching. `Sources/TouchDeck` is the app. `Sources/CTouch` binds the private MultitouchSupport and DisplayServices frameworks, and `probes/` holds the original feasibility checks.

## Known limits

- Brightness controls the built-in display only.
- External mice are also paused while the deck is up.
- Some system gestures (pinch, Mission Control) may still get through while it's open.

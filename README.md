# touchdeck

Hold **Control** and your MacBook trackpad turns into a control deck. A translucent overlay appears with:

- **Sliders** (left side of the trackpad): brightness, volume, and a third slider (mic input sensitivity to start). Your finger's vertical position sets the value.
- **Numpad** (right side of the trackpad): tap a cell to type that digit into the frontmost app.

Let go of Control to dismiss it. The panels are meant to be swapped out, so the numpad is only the first one.

## Typing guard

The overlay must never get in the way of normal typing:

- It appears only after Control has been held **alone** for about 200 ms.
- Pressing any other key while Control is held (Ctrl-C, Ctrl-A, …) cancels it, and the shortcut goes through as usual.
- The overlay never takes focus, so typed digits land in the app you're using.

## Status

Feasibility probes in `probes/` have been checked on macOS 27:

| Probe | API | Result |
|---|---|---|
| `mt.c` | MultitouchSupport (private): absolute finger x/y | ✅ normalized 0–1 positions, 96-byte finger struct |
| `av.c` | DisplayServices brightness, CoreAudio output volume + mic input gain | ✅ get and set all work |

```sh
clang probes/mt.c -o probes/mt -F/System/Library/PrivateFrameworks -framework MultitouchSupport -framework CoreFoundation && ./probes/mt
```

## Permissions needed

Accessibility and Input Monitoring, for the global Control-key tap and for blocking trackpad events while the overlay is up.

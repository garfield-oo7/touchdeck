# TouchDeck

Turn your MacBook trackpad into a control deck. Tap or hold **Control**, or another key you choose, and a glass panel appears. Your fingers on the trackpad map straight onto it.

<p align="center">
  <a href="docs/touchdeck.mp4"><img src="docs/touchdeck-preview.gif" width="320" alt="TouchDeck turning a MacBook trackpad into a deck of buttons"></a><br>
  <a href="docs/touchdeck.mp4">Watch the 50-second tour (with sound)</a>
</p>

## Install with a coding agent

Give this prompt to a coding agent that can run commands on your Mac and read this repository.

> Install TouchDeck on my Mac from https://github.com/garfield-oo7/touchdeck. Follow AGENTS.md, launch the app, and check that it works.

You'll need macOS 14 or later and a trackpad. Your agent can request Apple's Command Line Tools if they're missing. Approve that installer if it appears. On first launch, macOS asks you to grant TouchDeck **Accessibility**. Then hold Control (or your chosen trigger key) to try the deck.

| Controls | Dev | T3 (in T3 Code) | YouTube (on a video page) | Numpad (in Excel, Numbers, Calculator) |
|---|---|---|---|---|
| ![Controls](docs/controls.png) | ![Dev](docs/dev.png) | ![T3](docs/t3.png) | ![YouTube](docs/youtube.png) | ![Numpad](docs/numpad.png) |

| Browser (Safari, Firefox, Chrome, Edge, Brave) | Keynote | Mail | PowerPoint | Preview |
|---|---|---|---|---|
| ![Browser](docs/browser.png) | ![Keynote](docs/keynote.png) | ![Mail](docs/mail.png) | ![PowerPoint](docs/powerpoint.png) | ![Preview](docs/preview.png) |

## Using it

- **Trigger key:** Control opens the deck by default. To use another key, choose it in the menu bar under **Trigger Key**: Control, Option, Right Option, Right Command, or Fn (Globe). With Right Option or Right Command, the left key keeps working as usual. To open the deck only by holding the key, turn off **Tap … to Toggle Deck**. TouchDeck saves both settings for your Mac account and keeps them when you update.
- **Fn (Globe):** before you choose it, open **System Settings → Keyboard** and set **Press 🌐 key to** to **Do Nothing**. Otherwise macOS also shows emoji, starts dictation, or switches the input source when you press the key. Some external keyboards don't have it.
- **Open:** tap the trigger key (the deck stays open) or hold it (the deck closes when you let go).
- **Close:** tap the trigger key again or press Escape (or let go of the key, if you held it). Other keys go to your app as usual and leave the deck open.
- **Screens:** Controls, then a pad for the app in front if it has one, then Dev. The deck opens on the app's pad, or on Controls when there is none. In T3 Code that's the T3 pad; on a YouTube video in Safari or Firefox it's the YouTube pad, and on other pages the Browser pad; Keynote, Mail, PowerPoint and Preview have their own pads; in Excel, Numbers and Calculator it's the Numpad. You can add pads for other apps and sites (see below).
- **Switch screens:** swipe two fingers right to go to the screen on the right (left for the one on the left), or tap a name in the strip at the top.
- **Controls:**
  - Slide one finger up or down a column to set brightness, volume or mic level. Sliders only follow a single finger, so a two-finger swipe across them leaves them alone.
  - **Switch mic** and **Switch speakers** show the mic and output in use; tap one to switch to the next. iPhone (Continuity) mics and virtual devices are skipped; the menu bar lists them all.
  - Tap the button under the Volume or Mic slider to mute or unmute the output or the slider's mic. While muted, its icon is crossed out.
- **Dev:** a launcher for **Finder**, **Terminal**, **Settings** and **Notes**, plus **Screenshot** and **Lock**. The deck closes afterwards. Swap in your own apps and sites (see below).
- **T3:** the top two rows are your T3 Code threads. Tap one to open it (see [T3 threads](#t3-threads)). Below them, **Stop** the running turn, change the effort (**Effort -** and **Effort +** keep the deck open, so you can tap twice), or send a ready-made prompt: **Continue**, **Retry**, **Review**, **Compact**, **Push**.
- **YouTube:** play or pause, skip 10 seconds, change speed, captions, mute, theater, fullscreen and miniplayer. These buttons press YouTube's own shortcuts and keep the deck open. Restart and **Next video** sit in the bottom corners, away from the seek buttons. If a text box on the page has focus (search, a comment), the keys would type there, so the deck holds them back and asks you to click the page first.
- **Browser:** back and forward, find and step through the matches, zoom, the address field, reload, and new, reopened and closed tabs. Back, forward, zoom and the match buttons keep the deck open, so you can tap them several times. Chrome, Edge and Brave document the same keys, but the pad was written against Safari and Firefox.
- **Keynote and PowerPoint:** the same buttons in the same places. Move a shape one layer back or up, or all the way to the back or front, group and ungroup, copy and paste a style, go to the previous or next slide, fit the slide to the window, and play. The layer buttons and Previous and Next keep the deck open.
- **Mail:** reply, reply all, forward, new message, read or unread, flag, filter, get mail, attach, sidebar, junk and archive. Read/unread, Flag, Junk and Archive keep the deck open, so you can work down a mailbox. There is no Send button, so a wrong tap can't send a draft.
- **Preview:** previous and next page, zoom, fit, actual size, rotate, thumbnails, markup, highlight and full screen. Paging, zoom and rotate keep the deck open.
- **Numpad:** lift your finger on a key to type it. Rest on **⌫** to keep deleting.

Shortcuts that use the trigger key (Ctrl-C, Ctrl-click, Option-E, …) keep working. They never open the deck. While the deck is up, the trackpad works the deck. It doesn't move the cursor, and its clicks and scrolls don't reach your app. An external mouse keeps moving the cursor, clicking and scrolling. Its clicks leave a tapped-open deck open. While you hold the trigger key, a click comes with that key held (Control-click by default).

## Install

From a checkout on your Mac, run `scripts/install.sh` to build, sign, install to `~/Applications`, and launch TouchDeck. To uninstall later, run `scripts/uninstall.sh` (add `--keep-panels` to keep your pads).

On first launch, grant **Accessibility** in the setup window. That's the only permission. If you add `safari` buttons, Safari asks once whether TouchDeck may control it, so they can reuse open tabs.

TouchDeck opens at login (toggle it in the menu bar), and its menu has settings and device pickers. TouchDeck never changes a mic level unless you drag the Mic slider or choose **Microphone → Reset Mic to 52%** in the menu bar.

The install script signs with a local certificate ("TouchDeck Dev", or the identity in `TOUCHDECK_SIGN_IDENTITY`), so permissions survive rebuilds. Without one, you have to grant Accessibility again after each install.

## Customize

### Ask a coding agent

Open this repo in your coding agent, or give a local agent the guide from your installed app. To apply changes, the agent needs write access to `~/Library/Application Support/TouchDeck/` on the Mac that runs TouchDeck. An agent running elsewhere can generate the pad text for you to save there.

> Read `~/Applications/TouchDeck.app/Contents/Resources/customize-with-agent.md`. Add Reply and Archive buttons for Mail. Keep my other buttons and check what will appear when I open the deck.

For an older installation, point your agent to the [same guide in the repo](docs/customize-with-agent.md).

### Edit buttons yourself

Menu bar → **Edit Dev Pad…** opens a text file. One button per line:

```
# label  | icon          | action
Terminal | @app          | app Terminal
Docs     | book          | safari https://developer.apple.com/documentation/
Backup   | externaldrive | shell tmutil startbackup
Next tab | arrow.right   | stay keys ctrl+tab
```

- **Actions:** `safari URL` (reuses an open tab), `url URL`, `app NAME`, `shell COMMAND`, `shortcut NAME` (runs a [Shortcuts](https://support.apple.com/guide/shortcuts-mac/welcome/mac) shortcut, e.g. one that toggles a Focus), `type TEXT`, `send TEXT` (types it, then Return), `keys SHORTCUT` (`cmd+shift+m`, `esc`). Join several with `;`. `shell` takes the rest of the line, semicolons included, so put it last.
- **Icons:** an [SF Symbol](https://developer.apple.com/sf-symbols/) name, `@app` (the app's own icon), `@app:NAME`, or `-` for none.
- The next time the deck opens, it uses the new file. If a line can't be read, the screen says which one at the top. When an action fails (no such app, a shortcut errors), the deck stays open and says why.
- `shortcut` buttons keep the deck open; app and URL buttons close it. Start an action with `stay` to keep the deck open anyway, for a button you tap several times in a row.

### App pads

Menu bar → **Open Pads Folder…** opens `~/Library/Application Support/TouchDeck/Pads`, with the shipped pads in it to start from: `T3.txt`, `YouTube.txt`, `Browser.txt`, `Keynote.txt`, `Mail.txt`, `PowerPoint.txt` and `Preview.txt`. Each `NAME.txt` there is a pad, and NAME is its tab. It uses the Dev pad's lines plus one or more `@app` lines saying which app it's for, by bundle id or by name:

```
@app com.t3tools.t3code
Stop     | stop.fill       | keys cmd+opt+.
Effort + | plus.circle     | stay keys cmd+opt+up
Retry    | arrow.clockwise | send Try again.
```

- While that app is in front, the deck opens on its pad. A file without an `@app`, `@site`, or `@site-in` line never shows.
- `@site ADDRESS` shows the pad while the browser in front is on a page whose address starts with ADDRESS. `https://`, `www.` and case don't matter, so `@site youtube.com/watch` matches `https://www.youtube.com/watch?v=…` but not `music.youtube.com` or YouTube's search results. A site match wins over an app match. TouchDeck reads the address field with its Accessibility permission. Tested in Safari and Firefox.
- `@site-in BROWSER-BUNDLE-ID ADDRESS` limits a site rule to one browser. For example, put `@site-in org.mozilla.firefox youtube.com/watch` in `Firefox YouTube.txt` for a Firefox extension. Safari will still use its usual YouTube pad. Preview either browser with `TouchDeck --screens Firefox "https://www.youtube.com/watch?v=x"` or the same command with `Safari`.
- `@t3-threads N` puts N tiles for your T3 Code threads before the buttons, from 1 to 12. The T3 pad starts with `@t3-threads 8`. Tiles and buttons share the 16 cells.
- Your file wins over the shipped pads and the Numpad for the same app or site. A file with a shipped pad's name replaces that pad and keeps its place in line, after your other files, so the copies **Open Pads Folder…** writes never hide a pad of your own. If two of your other files claim one app, the first by name wins.
- To see what the deck would show for an app, and any lines it skipped: `TouchDeck --screens com.t3tools.t3code` (see Development).

## T3 threads

The T3 pad shows your T3 Code threads, one per tile. Tap a tile to open that thread in T3 Code. The deck closes.

The colour on a tile says what the thread needs:

- Orange: the agent waits for your answer or approval.
- Blue: it's running.
- Red: its last run failed.
- Green: a run finished since you last opened the thread.
- No colour: nothing new.

Tiles fill in that order, newest first within a colour. A thread keeps its tile while it stays among the best eight, so tiles don't reshuffle between opens. A refresh while the deck is open fills empty tiles and updates the others where they are. It never moves a thread to another tile.

Only threads you started and haven't settled show. Subagent, archived and snoozed threads are left out. Threads on the dev box are not included.

TouchDeck reads the threads from T3 Code's local server, whose address is in `~/.t3/userdata/server-runtime.json`. It reads them when the deck opens and when T3 Code comes to the front. The server wants a token, so TouchDeck mints a read-only one with the `t3` command (`~/.t3/bin/t3 auth session issue --scope orchestration:read`). The token stays in memory and is never written to disk. If the threads can't be read, the deck says "T3 threads unavailable" and keeps the tiles it had.

## Development

```sh
swift build && swift test
swift run TouchDeck --snapshot out.png --screen t3   # draw a screen (controls, dev, t3, youtube, numpad, browser, keynote, mail, powerpoint, preview), no permissions needed
swift run TouchDeck --screens com.microsoft.Excel    # the tabs for an app (bundle id or name), from your pad files
swift run TouchDeck --screens 'https://www.youtube.com/watch?v=x'   # the tabs for that page open in Safari
swift run TouchDeck --t3-threads                     # the thread tiles a fresh deck would show, read from T3 Code
/usr/bin/log stream --info --predicate 'subsystem == "com.garfield.touchdeck"'   # live logs
```

`Sources/TouchDeckCore` holds the pure, tested logic: layout, gestures, typing guard, the pad format, which screens show for which app, and which T3 threads get a tile. `Sources/TouchDeck` is the app. `Sources/CTouch` binds the private MultitouchSupport and DisplayServices frameworks, and `probes/` holds the original feasibility checks.

## Known limits

- Brightness controls the built-in display only.
- External mice are also paused while the deck is up.
- Some system gestures (pinch, Mission Control) may still get through while it's open.

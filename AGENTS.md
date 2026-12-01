# TouchDeck for coding agents

TouchDeck turns a MacBook trackpad into a deck of buttons. The person taps Control, a panel appears, and each finger on the trackpad lands on a button.
It shows a pad of buttons for the app in front, or for the site in front in a browser. Pads are plain text files, so you can set it up for someone by writing them.

## Setting it up for someone

Work through these steps in order.

1. **Install.** The person needs a Mac with a trackpad and the Xcode command line tools (`swift --version` works). Run `scripts/install.sh`. It builds the app, installs it to `~/Applications/TouchDeck.app` and launches it.
   - Signing matters. Without a local signing certificate, the script signs ad-hoc, and the person has to grant Accessibility again after every rebuild. Run in a terminal, the script offers to make one. Run by you without a terminal, it skips the offer and signs ad-hoc.
   - So before you install, ask the person to read `scripts/make-dev-cert.sh` and run it themselves. It creates a self-signed "TouchDeck Dev" code-signing certificate in their login keychain and asks for their Mac password. Don't run it for them.
   - On first launch, a setup window asks for **Accessibility**. Only the person can grant it, in System Settings. Wait until they say it's on.
2. **Ask what they do.** Which apps do they use most? Which sites? What do they repeat there? Look for shortcuts they press often, prompts they type, and apps or pages they open. Each answer is a button.
3. **Find bundle ids.** `osascript -e 'id of app "Name"'` prints an app's bundle id. An app name works too, but a bundle id survives renames.
4. **Write the pads.**
   - One file per app or site, at `~/Library/Application Support/TouchDeck/Pads/NAME.txt`. NAME is the tab's name. Create the folder with `mkdir -p` if it's missing.
   - Each file has one or more `@app BUNDLE-ID` or `@site ADDRESS` lines, then one `label | icon | action` line per button, up to 16.
   - `@site` pads are tested in Safari and Firefox only. Ask which browser the person uses. In another browser, have them open the page and tap Control to confirm the pad shows, since `--screens` with an address always pretends the page is in Safari.
   - Launchers (apps, URLs, scripts) go in the Dev pad, which shows everywhere. It lives at `~/Library/Application Support/TouchDeck/DevPad.txt`. If the file is missing, start from `DevPad.defaultText` in `Sources/TouchDeckCore/ConfigPanel.swift` and write the whole file.
   - The format is in the README under [Customize](README.md#customize) (actions, icons, `stay`) and [App pads](README.md#app-pads) (`@app`, `@site`, `@t3-threads`). Icons are SF Symbol names.
5. **Check each pad.** Run `~/Applications/TouchDeck.app/Contents/MacOS/TouchDeck --screens APP` with a bundle id or app name, or `--screens 'https://...'` with a page address in quotes. It prints the tabs the deck would show, the one it opens on, each button, and an `error:` line for every line it skipped. Fix the file until there are no `error:` lines. The app needs no restart. The deck rereads the files each time it opens. Afterwards, check the app still runs (`pgrep -x TouchDeck`) and `open ~/Applications/TouchDeck.app` if not. It quits when it starts while a `--screens` run is going.
6. **Hand over.** Tell the person to bring that app or page to the front and tap Control to try it.

Here is a pad for Calendar:

```
@app com.apple.iCal
Today | calendar                   | keys cmd+t
Week  | calendar.day.timeline.left | keys cmd+2
Next  | chevron.right              | stay keys cmd+right
New   | plus                       | keys cmd+n
```

Some pads ship with the app, and some of what ships is the owner's own.
- The default Dev pad holds the owner's launchers, T3 Code and a T3 box at a private IP. Replace them with the person's.
- The T3 pad only matters to people who use T3 Code. It never shows otherwise, so leave it.
- The YouTube pad shows on YouTube video pages.
- The Browser, Keynote, Mail, PowerPoint and Preview pads show in those apps. The Browser pad covers Safari, Firefox, Chrome, Edge and Brave.
- A file in the Pads folder with a shipped pad's name (`YouTube.txt`, `Mail.txt`, ...) replaces that pad. Before you write one, read the shipped pad in `Sources/TouchDeckCore/AppPad.swift` (`--screens` shows labels but not keys) and ask whether the person wants it changed.

## Changing the code

```sh
swift build && swift test
swift run TouchDeck --snapshot out.png --screen youtube   # draw a screen with fake touches (controls, dev, t3, youtube, numpad, browser, keynote, mail, powerpoint, preview)
```

`Sources/TouchDeckCore` is the pure logic, with tests in `Tests/TouchDeckCoreTests`. It covers layout, gestures, the pad format, and which screens show for which app or page. `Sources/TouchDeck` is the app, including the trackpad, the overlay, actions, and reading the browser's address field. Put new logic in Core with a test. Keep the app side thin. See [Development](README.md#development) for more commands.

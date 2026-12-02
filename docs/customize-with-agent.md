# Customize TouchDeck for someone

You can add or change buttons by editing text files in the person's Mac account. Start with what they asked for. For “add Reply and Archive in Mail,” you already know the app and the buttons. For “set up my deck,” ask which app or site they use and what they do there repeatedly.

## Find the right pad

1. Check the installed deck before editing. Substitute the app name, bundle ID, or full page URL for `Mail`.

   ```sh
   deck="$HOME/Applications/TouchDeck.app/Contents/MacOS/TouchDeck"
   "$deck" --screens Mail
   ```

2. Read the existing files under `~/Library/Application Support/TouchDeck/`. The `DevPad.txt` file holds buttons available everywhere. Each `Pads/NAME.txt` file defines a tab named NAME for an app or website. The menu bar's **Edit Dev Pad…** and **Open Pads Folder…** commands create editable copies of the corresponding defaults if missing.
3. Edit the matching pad in place. Keep the person's other buttons, order, comments, and matching rules. If the button already exists, update it. If the app or site has no pad, create the `Pads` folder if needed and add a UTF-8 text file there.

Only one contextual pad opens at a time. A site match wins over an app match. Within either group, TouchDeck tries custom pad names in filename order, then the shipped pads. A file with a shipped name replaces that pad in its original position. If you override the built-in Numpad for an app, that app opens on your pad.

If `DevPad.txt` is missing and you're working from a checkout, start from `DevPad.defaultText` in `Sources/TouchDeckCore/ConfigPanel.swift`. Writing a partial file replaces the whole default Dev pad. To get the exact actions for a shipped pad, use **Open Pads Folder…** and read its text file. In a checkout, the same definitions are in `Sources/TouchDeckCore/AppPad.swift`. The `--screens` preview lists button labels.

## Turn the request into buttons

For example, these button lines belong in the matching Mail pad. If the installed deck already includes them, keep the existing rows.

```text
@app com.apple.mail
Reply   | arrowshape.turn.up.left.fill | keys cmd+r
Archive | archivebox.fill              | keys ctrl+cmd+a
```

Use one or more `@app` or `@site` lines for a contextual pad. An app name works, or get its bundle ID with `osascript -e 'id of app "Mail"'`. For a website use an address prefix such as `@site youtube.com/watch`. Omit matching rules in `DevPad.txt`.

If a request depends on a browser extension, ask which browser has it and which keys the person uses. For a Firefox-only YouTube layout, copy the existing YouTube buttons to `Pads/Firefox YouTube.txt` and **replace** its `@site` line with `@site-in org.mozilla.firefox youtube.com/watch`. A separate `@site` line would still match every browser. Change only the requested buttons in the copy. The original YouTube pad still serves other browsers. Use the browser’s bundle ID in `@site-in`. If another custom site pad matches the same page, the first filename wins. For a Firefox-wide pad, use `@app org.mozilla.firefox`.

Each button is `label | icon | action`. Use an SF Symbol name or `-` for no icon. Each pad fits 16 cells, including any cells reserved by `@t3-threads N`. If the pad is full, ask which button to replace.

| What the person wants | Example action |
|---|---|
| Press a shortcut and keep the pad open for another tap | `stay keys cmd+right` |
| Insert text they can edit | `type Thanks for the update.` |
| Type a prompt and press Return | `send Summarize this thread.` |
| Open an app or a page | `app Terminal` or `url https://example.com` |
| Open a page in Safari and reuse its tab | `safari https://example.com` |
| Run their named macOS Shortcut | `shortcut Start Focus` |
| Run their own script | `shell /bin/zsh "$HOME/Scripts/start-session.zsh"` |

Use the person's actual shortcut names and script paths. Join actions with `;` to run them in order. Put `shell` last because it consumes the rest of the line. Put longer workflows in the script or macOS Shortcut so the person can change them independently of the pad.

## Check the result

Run the same `--screens` command again. Check the `opens on:` line for a contextual pad, the button labels under the intended tab, and any `error:` lines for the file you edited. This command lists the buttons without pressing them.

For a site, also check a URL outside the intended prefix. A URL alone previews Safari. For a browser-specific rule, run `"$deck" --screens Firefox "https://www.youtube.com/watch?v=x"`, then repeat with Safari to check the fallback. Safari and Firefox have been tested with live pages. For another browser, confirm the match with that browser in front.

After the preview exits, check that the menu bar app is running with `pgrep -x TouchDeck`. If it stopped, run `open "$HOME/Applications/TouchDeck.app"`.

Tell the person which file changed and which buttons to expect. Have them bring the app or page forward and tap Control (or the trigger key they chose). TouchDeck reads the change the next time the deck opens. For a global button, switch to the Dev tab.

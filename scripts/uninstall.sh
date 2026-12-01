#!/bin/zsh
# Removes TouchDeck: the app, its login item, settings, Dev pad file and privacy
# permissions.
#
#   scripts/uninstall.sh               # asks before removing
#   scripts/uninstall.sh --yes         # no questions
#   scripts/uninstall.sh --keep-panels # keep ~/Library/Application Support/TouchDeck (your pads)
#
# The signing identity is left in your keychain; the end of the output says how to
# delete it.
set -euo pipefail

BUNDLE_ID="com.garfield.touchdeck"
APP="$HOME/Applications/TouchDeck.app"
SUPPORT="$HOME/Library/Application Support/TouchDeck"
assume_yes=0
keep_panels=0
for arg in "$@"; do
  case "$arg" in
    -y|--yes) assume_yes=1 ;;
    --keep-panels) keep_panels=1 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

echo "This removes:"
echo "  • $APP"
echo "  • TouchDeck's login item, settings and privacy permissions"
(( keep_panels )) || echo "  • $SUPPORT (your Dev pad)"
if (( ! assume_yes )); then
  read -q "reply?Continue? [y/N] " || { echo; echo "Nothing removed."; exit 1; }
  echo
fi

if pgrep -xq TouchDeck; then
  echo "→ quitting TouchDeck"
  osascript -e "quit app id \"$BUNDLE_ID\"" 2>/dev/null || true
  for _ in {1..20}; do pgrep -xq TouchDeck || break; sleep 0.1; done
  pkill -x TouchDeck 2>/dev/null || true
fi

if [[ -x "$APP/Contents/MacOS/TouchDeck" ]]; then
  echo "→ removing login item"
  "$APP/Contents/MacOS/TouchDeck" --unregister-login-item 2>/dev/null || true
fi

echo "→ removing app"
rm -rf "$APP"

if (( ! keep_panels )); then
  echo "→ removing $SUPPORT"
  rm -rf "$SUPPORT"
fi

echo "→ removing settings and permissions"
defaults delete "$BUNDLE_ID" 2>/dev/null || true
tccutil reset All "$BUNDLE_ID" >/dev/null 2>&1 || true

echo "✓ TouchDeck removed."
echo
echo "To also delete the \"TouchDeck Dev\" signing identity (if you created one):"
echo "  security delete-identity -c \"TouchDeck Dev\" ~/Library/Keychains/login.keychain-db"

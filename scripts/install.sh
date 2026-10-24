#!/bin/zsh
# Builds TouchDeck, installs it to ~/Applications/TouchDeck.app and launches it.
#
#   scripts/install.sh              # release build, install, launch
#   scripts/install.sh --debug      # debug build
#   scripts/install.sh --no-open    # don't launch afterwards
#
# The app is installed at a fixed path and signed with a stable local identity so macOS
# keeps its Accessibility and Input Monitoring grants across rebuilds. It uses
# "TouchDeck Dev" (scripts/make-dev-cert.sh), else an existing "Murmur Dev", else
# TOUCHDECK_SIGN_IDENTITY if set. Without one it signs ad-hoc, and the permissions have
# to be granted again after every build.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
BUNDLE_ID="com.garfield.touchdeck"
DEST="$HOME/Applications/TouchDeck.app"
open_app=1
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --no-open) open_app=0 ;;
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

has_identity() { security find-identity -p codesigning | grep -q "\"$1\""; }

# The designated code requirement is what TCC stores with a grant and re-checks on
# every access. Ad-hoc: `cdhash H"…"` (new every build); a certificate:
# `identifier … and certificate leaf = H"…"` (stable).
designated_requirement() {
  codesign -d -r- "$1" 2>/dev/null | grep -o 'designated => .*' || true
}

echo "→ building ($CONFIG)"
swift build -c "$CONFIG" --product TouchDeck
bin_dir=$(swift build -c "$CONFIG" --show-bin-path)

echo "→ assembling TouchDeck.app"
app="build/TouchDeck.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/TouchDeck" "$app/Contents/MacOS/TouchDeck"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist"

identity="${TOUCHDECK_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  for candidate in "TouchDeck Dev" "Murmur Dev"; do
    if has_identity "$candidate"; then identity="$candidate"; break; fi
  done
fi
if [[ -z "$identity" && -t 0 ]]; then
  read -q "reply?No local signing identity. Create \"TouchDeck Dev\" now (keeps permissions across rebuilds)? [y/N] " || true
  echo
  if [[ "${reply:-n}" == y ]]; then scripts/make-dev-cert.sh && identity="TouchDeck Dev"; fi
fi
if [[ -n "$identity" ]] && has_identity "$identity"; then
  echo "→ signing with \"$identity\""
  sign_as="$identity"
else
  echo "⚠︎ no signing identity (run scripts/make-dev-cert.sh); signing ad-hoc."
  echo "  Accessibility and Input Monitoring will need re-granting after each build."
  sign_as="-"
fi
codesign --force --options runtime --timestamp=none --identifier "$BUNDLE_ID" --sign "$sign_as" "$app"
codesign --verify --strict "$app"

if pgrep -xq TouchDeck; then
  echo "→ quitting running TouchDeck"
  osascript -e "quit app id \"$BUNDLE_ID\"" 2>/dev/null || pkill -x TouchDeck || true
  for _ in {1..20}; do pgrep -xq TouchDeck || break; sleep 0.1; done
  pkill -x TouchDeck 2>/dev/null || true
fi

echo "→ installing to $DEST"
mkdir -p "$(dirname "$DEST")"
# The requirement of the last build this script installed (kept in defaults, since the
# grant may belong to a copy that no longer exists, e.g. an old build/ app).
old_requirement=$(defaults read "$BUNDLE_ID" installedRequirement 2>/dev/null || true)
[[ -z "$old_requirement" && -d "$DEST" ]] && old_requirement=$(designated_requirement "$DEST")
rm -rf "$DEST"
ditto "$app" "$DEST"

# TCC keeps the requirement the app had when a permission was granted and denies
# access when the running binary no longer satisfies it, while System Settings still
# shows the toggle on. When the requirement changes, drop the dead records so the app
# can register afresh.
new_requirement=$(designated_requirement "$DEST")
if [[ -n "$old_requirement" && "$old_requirement" != "$new_requirement" ]]; then
  echo "→ code requirement changed; resetting TouchDeck's permission records"
  echo "  was: ${old_requirement#designated => }"
  echo "  now: ${new_requirement#designated => }"
  tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset ListenEvent "$BUNDLE_ID" >/dev/null 2>&1 || true
  # Let the app show the system prompts again; that re-adds it with the new requirement.
  defaults delete "$BUNDLE_ID" askedForAccessibility 2>/dev/null || true
  defaults delete "$BUNDLE_ID" askedForInputMonitoring 2>/dev/null || true
  echo "  Re-grant both in the TouchDeck setup window."
fi
defaults write "$BUNDLE_ID" installedRequirement -string "$new_requirement"

if (( open_app )); then
  echo "→ launching"
  open "$DEST"
fi
echo "✓ TouchDeck installed. Hold Control to show the deck."

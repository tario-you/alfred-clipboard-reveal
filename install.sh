#!/bin/sh
# Builds the helper and adds the Karabiner rule to Complex Modifications.
# PREFIX sets where the helper goes (default ~/.config/alfred-clip-reveal).
set -eu

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
PREFIX=${PREFIX:-"$HOME/.config/alfred-clip-reveal"}
ASSETS="$HOME/.config/karabiner/assets/complex_modifications"
HELPER="$PREFIX/alfred_clip_reveal"

command -v swiftc >/dev/null || { echo "swiftc not found: install the Xcode Command Line Tools (xcode-select --install)"; exit 1; }
[ -d "/Library/Application Support/org.pqrs/Karabiner-Elements" ] || echo "warning: Karabiner-Elements is not installed (https://karabiner-elements.pqrs.org)"

mkdir -p "$PREFIX" "$ASSETS"
swiftc -O "$HERE/alfred_clip_reveal.swift" -o "$HELPER"
sed "s|__HELPER__|$HELPER|g" "$HERE/karabiner-rule.json" > "$ASSETS/alfred-clip-reveal.json"
echo "helper: $HELPER"
echo "rule:   $ASSETS/alfred-clip-reveal.json"

# Alfred's clipboard settings: Return must copy, not paste, and the rule assumes Option+C.
PREFS=$(/usr/bin/plutil -extract current raw "$HOME/Library/Application Support/Alfred/prefs.json" 2>/dev/null || true)
CLIP="$PREFS/preferences/features/clipboard/prefs.plist"
if [ -f "$CLIP" ]; then
  if [ "$(/usr/bin/plutil -extract autoPaste raw "$CLIP" 2>/dev/null || echo false)" = "true" ]; then
    echo "warning: Alfred > Features > Clipboard History has \"Auto-Paste on return\" on; turn it off, or Cmd+Return will paste the item too"
  fi
  if [ "$(/usr/bin/plutil -extract hotkey.key raw "$CLIP" 2>/dev/null)" != 8 ] || [ "$(/usr/bin/plutil -extract hotkey.mod raw "$CLIP" 2>/dev/null)" != 524288 ]; then
    echo "note: your clipboard viewer hotkey is not Option+C; edit the first \"from\" in the rule to match it"
  fi
fi

echo
echo "Last step: Karabiner-Elements > Settings > Complex Modifications > Add predefined rule >"
echo "\"Alfred Clipboard Reveal\" > Enable."

#!/bin/sh
# Removes the helper and the predefined rule. Remove the enabled rule in
# Karabiner-Elements > Settings > Complex Modifications as well.
set -eu
PREFIX=${PREFIX:-"$HOME/.config/alfred-clip-reveal"}
rm -f "$PREFIX/alfred_clip_reveal" "$PREFIX/alfred_clip.log" "$PREFIX/alfred_clip.count"
rmdir "$PREFIX" 2>/dev/null || true
rm -f "$HOME/.config/karabiner/assets/complex_modifications/alfred-clip-reveal.json"
echo "removed; text files saved by Cmd+Return stay in ~/Library/Application Support/Alfred/Workflow Data/clipboard-text"

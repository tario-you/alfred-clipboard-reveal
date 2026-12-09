# Alfred Clipboard Reveal

Press **⌘↩** on any item in Alfred's Clipboard History viewer and Finder shows it.

| Item | What Finder shows |
|---|---|
| Copied files | The files themselves |
| Image | Alfred's stored copy, `~/Library/Application Support/Alfred/Databases/clipboard.alfdb.data/<sha1>.tiff` |
| Text that is a path (`~/x`, `/x`, `file:///x`) to a file that exists | That file |
| Any other text | A `.txt` holding the text, saved once to `~/Library/Application Support/Alfred/Workflow Data/clipboard-text/` |

You keep Alfred's own viewer: the compact list, the preview on the right, its search. Nothing replaces it.

## Why it needs Karabiner

Alfred's clipboard viewer has no setting or workflow hook for its keys; its own ⌘↩ saves the item as a snippet. Alfred also never becomes the front app while the viewer is up, so a plain app-specific key remap never sees it. This uses [Karabiner-Elements](https://karabiner-elements.pqrs.org) instead:

1. Your viewer hotkey (**⌥C** by default) still opens the viewer. Karabiner also sets a variable and starts `alfred_clip_reveal --watch`, which watches for Alfred's window and clears the variable once the window is gone.
2. **⌘↩** while the variable is set runs `alfred_clip_reveal` and sends a plain **↩**, so Alfred copies the item and closes. The helper reads what landed on the pasteboard and reveals it.
3. Everywhere else, and in Alfred's main search bar, ⌘↩ is left alone.

The helper is a small Swift program that does its work in-process: no AppleScript or subprocesses on the keypress. Alfred stores each clipboard image under the SHA-1 of its bytes, which is how an image on the pasteboard is matched to its stored file.

## Requirements

- macOS, [Alfred 5](https://www.alfredapp.com) with the Powerpack and Clipboard History on
- [Karabiner-Elements](https://karabiner-elements.pqrs.org)
- Xcode Command Line Tools for `swiftc` (`xcode-select --install`)
- In Alfred › Features › Clipboard History, **Auto-Paste on return** off (the default). Otherwise ⌘↩ also pastes the item.

## Install

```sh
git clone https://github.com/tario-you/alfred-clipboard-reveal.git
cd alfred-clipboard-reveal
./install.sh
```

Then in Karabiner-Elements › Settings › Complex Modifications › **Add predefined rule**, enable **Alfred Clipboard Reveal**.

`install.sh` builds the helper into `~/.config/alfred-clip-reveal/` (set `PREFIX` to change it), writes the rule to `~/.config/karabiner/assets/complex_modifications/`, and warns if auto-paste is on or your viewer hotkey is not ⌥C. For another hotkey, edit the first `from` in `karabiner-rule.json` before installing. The rule also clears its variable on ⌘Space, Alfred's default search hotkey; change that one too if yours differs.

## Troubleshooting

Every press adds a line to `~/.config/alfred-clip-reveal/alfred_clip.log`:

```
2026-12-09T20:14:42Z watch: window up 64.0 ms
2026-12-09T20:14:44Z reveal: text file 137.5 ms
2026-12-09T20:14:44Z watch: cleared 2671.0 ms
```

- No `watch:` lines after ⌥C: the rule is not enabled, or the hotkey in the rule differs from Alfred's.
- `watch: no window`: Alfred's window did not appear within a second of the hotkey.
- `reveal: ..., no copy seen`: Alfred did not put the item on the pasteboard within 150 ms; Finder showed whatever was there.

## Test

```sh
python3 -m unittest discover -s tests
```

`tests/test_rule.py` replays key presses through `karabiner-rule.json`. `tests/test_helper.py` builds the helper and runs it against a private pasteboard in a throwaway `HOME`, for files, an image, paths and plain text; it touches neither your clipboard nor Finder.

## Uninstall

```sh
./uninstall.sh
```

Then remove the rule in Karabiner-Elements › Settings › Complex Modifications.

## License

MIT

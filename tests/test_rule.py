#!/usr/bin/env python3
"""Replays key presses through karabiner-rule.json.

Karabiner picks the first manipulator whose from key, mandatory modifiers and
conditions match, and sends its to events without the mandatory modifiers. Alfred
never becomes the front app while its viewer is up, so the rule keys off the
alfred_clipboard_viewer variable alone; the helper's --watch clears it when the
window goes.
"""
import json
import unittest
from pathlib import Path

RULE = json.loads((Path(__file__).resolve().parent.parent / "karabiner-rule.json").read_text())["rules"][0]
GENERIC = {"option": {"left_option", "right_option"}, "command": {"left_command", "right_command"}}
HELPER = "'__HELPER__'"


class Keyboard:
    def __init__(self):
        self.vars = {}

    def press(self, *keys):
        *mods, key = keys
        for m in RULE["manipulators"]:
            frm = m["from"]
            need = frm.get("modifiers", {}).get("mandatory", [])
            if frm["key_code"] != key or sorted(need) != sorted(n for n in GENERIC if set(mods) & GENERIC[n]):
                continue
            if any(self.vars.get(c["name"], 0) != c["value"] for c in m.get("conditions", [])):
                continue
            out = []
            for e in m["to"]:
                if "set_variable" in e:
                    self.vars[e["set_variable"]["name"]] = e["set_variable"]["value"]
                elif "key_code" in e:
                    out.append((e["key_code"], tuple(e.get("modifiers", []))))
                else:
                    out.append(("shell", e["shell_command"]))
            return out
        return [(key, tuple(mods))]


class Rule(unittest.TestCase):
    def test_hotkey_still_opens_the_viewer_and_starts_the_watcher(self):
        self.assertEqual(Keyboard().press("left_option", "c"),
                         [("c", ("left_option",)), ("shell", HELPER + " --watch")])

    def test_cmd_return_in_the_viewer_copies_then_reveals(self):
        kb = Keyboard()
        kb.press("left_option", "c")
        self.assertEqual(kb.press("left_command", "return_or_enter"), [("shell", HELPER), ("return_or_enter", ())])
        self.assertEqual(kb.press("left_command", "return_or_enter"), [("return_or_enter", ("left_command",))])

    def test_cmd_return_elsewhere_is_untouched(self):
        kb = Keyboard()
        self.assertEqual(kb.press("left_command", "return_or_enter"), [("return_or_enter", ("left_command",))])
        kb.press("left_option", "c")
        kb.vars["alfred_clipboard_viewer"] = 0  # the watcher, once Alfred's window is gone
        self.assertEqual(kb.press("left_command", "return_or_enter"), [("return_or_enter", ("left_command",))])

    def test_switching_to_alfreds_search_clears_it(self):
        kb = Keyboard()
        kb.press("left_option", "c")
        self.assertEqual(kb.press("left_command", "spacebar"), [("spacebar", ("left_command",))])
        self.assertEqual(kb.press("left_command", "return_or_enter"), [("return_or_enter", ("left_command",))])


if __name__ == "__main__":
    unittest.main()

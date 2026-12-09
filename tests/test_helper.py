#!/usr/bin/env python3
"""Runs the built helper against a private pasteboard in a throwaway HOME.

Fills the pasteboard the way Alfred does when Return copies an item (files, an image,
text), runs alfred_clip_reveal with ALFRED_CLIP_DRY_RUN=1, and checks the path it
would reveal. Needs swiftc and osascript; touches neither the real pasteboard nor Finder.
"""
import hashlib
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BOARD = "alfred-clip-reveal-test"


def js(code):
    subprocess.run(["osascript", "-l", "JavaScript", "-e",
                    "ObjC.import('AppKit');var pb=$.NSPasteboard.pasteboardWithName('%s');pb.clearContents;%s" % (BOARD, code)],
                   check=True, capture_output=True)


def put_text(text):
    js("pb.setStringForType(%s,'public.utf8-plain-text')" % json.dumps(text))


class Helper(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.home = Path(cls.tmp.name)
        cls.bin = cls.home / "alfred_clip_reveal"
        subprocess.run(["swiftc", "-O", str(ROOT / "alfred_clip_reveal.swift"), "-o", str(cls.bin)], check=True)
        cls.store = cls.home / "Library/Application Support/Alfred/Databases/clipboard.alfdb.data"
        cls.store.mkdir(parents=True)
        cls.texts = cls.home / "texts"

    @classmethod
    def tearDownClass(cls):
        subprocess.run(["osascript", "-l", "JavaScript", "-e",
                        "ObjC.import('AppKit');$.NSPasteboard.pasteboardWithName('%s').releaseGlobally" % BOARD], capture_output=True)
        cls.tmp.cleanup()

    def reveal(self):
        env = dict(os.environ, HOME=str(self.home), ALFRED_CLIP_PASTEBOARD=BOARD, ALFRED_CLIP_DRY_RUN="1",
                   ALFRED_CLIP_WAIT_MS="0", ALFRED_CLIP_TEXT_DIR=str(self.texts))
        return subprocess.run([str(self.bin)], env=env, capture_output=True, text=True, check=True).stdout.splitlines()

    def test_files_reveal_themselves(self):
        a, b = self.home / "a.txt", self.home / "b.txt"
        a.write_text("a"), b.write_text("b")
        js("pb.writeObjects($([%s].map(p=>$.NSURL.fileURLWithPath(p))))" % ",".join(repr(str(p)) for p in (a, b)))
        self.assertEqual(self.reveal(), [str(a), str(b)])

    def test_image_reveals_alfreds_stored_copy(self):
        tiff = self.home / "img.tiff"
        subprocess.run(["sips", "-s", "format", "tiff", "/System/Library/CoreServices/Finder.app/Contents/Resources/Finder.icns",
                        "--out", str(tiff)], check=True, capture_output=True)
        stored = self.store / (hashlib.sha1(tiff.read_bytes()).hexdigest() + ".tiff")
        stored.write_bytes(tiff.read_bytes())
        js("pb.setDataForType($.NSData.dataWithContentsOfFile(%r),'public.tiff')" % str(tiff))
        self.assertEqual(self.reveal(), [str(stored)])

    def test_text_path_reveals_the_file(self):
        target = self.home / "notes.md"
        target.write_text("x")
        for text in (f"  {target} \n", f"file://{target}"):
            put_text(text)
            self.assertEqual(self.reveal(), [str(target)], text)

    def test_other_text_becomes_a_txt_file(self):
        text = "call Bob at 3pm\nsecond line"
        put_text(text)
        [path] = self.reveal()
        self.assertTrue(path.startswith(str(self.texts) + "/call Bob at 3pm second line "), path)
        self.assertEqual(Path(path).read_text(), text)
        self.assertEqual(self.reveal(), [path])  # same text, same file

    def test_missing_path_is_just_text(self):
        put_text("/no/such/file.txt")
        [path] = self.reveal()
        self.assertTrue(path.startswith(str(self.texts)), path)


if __name__ == "__main__":
    unittest.main()

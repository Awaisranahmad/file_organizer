"""Tests for python/file_watcher.py (and the scheduler wiring around it).

Runs with the stdlib only: watchdog is stubbed out, no API key, no
network, no real filesystem watching. Run from the repo root:

    python3 -m unittest discover -s python/tests -v
"""
import importlib.util
import json
import os
import py_compile
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

PYTHON_DIR = Path(__file__).resolve().parent.parent


def _load_file_watcher():
    """Import file_watcher.py with a stubbed watchdog module."""
    if "watchdog" not in sys.modules:
        watchdog = types.ModuleType("watchdog")
        events = types.ModuleType("watchdog.events")
        observers = types.ModuleType("watchdog.observers")

        class _Handler:
            def __init__(self, *args, **kwargs):
                pass

        events.FileSystemEventHandler = _Handler
        observers.Observer = object
        sys.modules["watchdog"] = watchdog
        sys.modules["watchdog.events"] = events
        sys.modules["watchdog.observers"] = observers
    spec = importlib.util.spec_from_file_location(
        "file_watcher_under_test", PYTHON_DIR / "file_watcher.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


fw = _load_file_watcher()


class FakeEvent:
    def __init__(self, path, is_directory=False):
        self.src_path = path
        self.is_directory = is_directory


class HandlerCase(unittest.TestCase):
    """End-to-end checks through OrganizerHandler._handle."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.watch = self.root / "watch"
        self.watch.mkdir()
        self.rules_path = self.root / "rules.json"
        self.handler = fw.OrganizerHandler(str(self.watch), str(self.rules_path))

    def tearDown(self):
        self.tmp.cleanup()

    def write_rules(self, rules):
        self.rules_path.write_text(json.dumps(rules), encoding="utf-8")

    def make_file(self, name, size=100):
        path = self.watch / name
        path.write_bytes(b"x" * size)
        return path

    def handle(self, path):
        # No exception may ever escape _handle: the observer thread
        # depends on it.
        self.handler._handle(FakeEvent(str(path)))

    def test_move_to_destination(self):
        dest = self.root / "pics"
        self.write_rules([{
            "name": "Images", "extensions": [".jpg", ".png"],
            "maxSizeMB": 0, "destinationPath": str(dest),
            "action": "move", "enabled": True,
        }])
        pic = self.make_file("photo.JPG")  # uppercase ext must match
        self.handle(pic)
        self.assertFalse(pic.exists())
        self.assertTrue((dest / "photo.JPG").exists())

    def test_first_match_wins(self):
        first = self.root / "first"
        second = self.root / "second"
        self.write_rules([
            {"name": "First", "extensions": [".jpg"],
             "destinationPath": str(first), "action": "move"},
            {"name": "Second", "extensions": [".jpg"],
             "destinationPath": str(second), "action": "move"},
        ])
        pic = self.make_file("a.jpg")
        self.handle(pic)
        self.assertTrue((first / "a.jpg").exists())
        self.assertFalse((second / "a.jpg").exists())

    def test_large_file_goes_to_large_destination(self):
        normal = self.root / "docs"
        large = self.root / "big-docs"
        self.write_rules([{
            "name": "Docs", "extensions": [".pdf"], "maxSizeMB": 0.00001,
            "destinationPath": str(normal),
            "largeDestinationPath": str(large), "action": "move",
        }])
        big = self.make_file("report.pdf", size=5000)
        self.handle(big)
        self.assertTrue((large / "report.pdf").exists())
        self.assertFalse((normal / "report.pdf").exists())

    def test_disabled_rule_is_skipped(self):
        dest = self.root / "pics"
        self.write_rules([{
            "name": "Images", "extensions": [".jpg"],
            "destinationPath": str(dest), "action": "move", "enabled": False,
        }])
        pic = self.make_file("photo.jpg")
        self.handle(pic)
        self.assertTrue(pic.exists())
        self.assertFalse((dest / "photo.jpg").exists())

    def test_bad_rule_does_not_kill_watcher(self):
        # Regression: maxSizeMB "abc" used to raise ValueError out of
        # _handle and kill the observer thread. The bad rule is skipped
        # and the next good rule still applies.
        dest = self.root / "pics"
        self.write_rules([
            {"name": "Bad size", "extensions": [".jpg"], "maxSizeMB": "abc",
             "destinationPath": str(dest), "action": "move"},
            {"name": "Good", "extensions": [".jpg"],
             "destinationPath": str(dest), "action": "move"},
        ])
        pic = self.make_file("photo.jpg")
        self.handle(pic)  # must not raise
        self.assertTrue((dest / "photo.jpg").exists())

    def test_non_list_rules_file_does_not_crash(self):
        # Regression: rules.json holding a JSON object (not a list)
        # used to raise AttributeError out of _handle.
        self.rules_path.write_text(json.dumps({"name": "not a list"}))
        pic = self.make_file("photo.jpg")
        self.handle(pic)  # must not raise
        self.assertTrue(pic.exists())

    def test_corrupt_rules_file_does_not_crash(self):
        self.rules_path.write_text("{not json")
        pic = self.make_file("photo.jpg")
        self.handle(pic)  # must not raise
        self.assertTrue(pic.exists())

    def test_unknown_action_moves_nothing(self):
        # Previously any unknown action silently fell through to move.
        dest = self.root / "pics"
        self.write_rules([{
            "name": "Weird", "extensions": [".jpg"],
            "destinationPath": str(dest), "action": "teleport",
        }])
        pic = self.make_file("photo.jpg")
        self.handle(pic)
        self.assertTrue(pic.exists())
        self.assertFalse((dest / "photo.jpg").exists())

    def test_delete_action(self):
        self.write_rules([{
            "name": "Trash tmp", "extensions": [".tmp"],
            "destinationPath": "", "action": "delete",
        }])
        junk = self.make_file("scratch.tmp")
        self.handle(junk)
        self.assertFalse(junk.exists())

    def test_copy_keeps_original(self):
        dest = self.root / "backup"
        self.write_rules([{
            "name": "Backup", "extensions": [".txt"],
            "destinationPath": str(dest), "action": "copy",
        }])
        note = self.make_file("note.txt")
        self.handle(note)
        self.assertTrue(note.exists())
        self.assertTrue((dest / "note.txt").exists())

    def test_move_to_watch_folder_itself_is_skipped(self):
        # Regression: destination == watch folder made a move rename
        # photo.jpg -> photo_1.jpg in place; the new file retriggered
        # the rule, renaming forever (photo_2, photo_3, ...).
        self.write_rules([{
            "name": "Loop", "extensions": [".jpg"],
            "destinationPath": str(self.watch), "action": "move",
        }])
        pic = self.make_file("photo.jpg")
        self.handle(pic)
        self.assertTrue(pic.exists())
        self.assertFalse((self.watch / "photo_1.jpg").exists())

    def test_copy_to_watch_folder_itself_is_skipped(self):
        # Same loop with copy: each duplicate retriggered the rule
        # and filled the folder with copies.
        self.write_rules([{
            "name": "Loop", "extensions": [".txt"],
            "destinationPath": str(self.watch) + os.sep, "action": "copy",
        }])
        note = self.make_file("note.txt")
        self.handle(note)
        self.assertTrue(note.exists())
        self.assertFalse((self.watch / "note_1.txt").exists())

    def test_large_destination_watch_folder_is_skipped(self):
        self.write_rules([{
            "name": "Docs", "extensions": [".pdf"], "maxSizeMB": 0.00001,
            "destinationPath": str(self.root / "docs"),
            "largeDestinationPath": str(self.watch), "action": "move",
        }])
        big = self.make_file("report.pdf", size=5000)
        self.handle(big)
        self.assertTrue(big.exists())
        self.assertFalse((self.watch / "report_1.pdf").exists())

    def test_name_collision_gets_numbered(self):
        dest = self.root / "pics"
        dest.mkdir()
        (dest / "photo.jpg").write_bytes(b"old")
        self.write_rules([{
            "name": "Images", "extensions": [".jpg"],
            "destinationPath": str(dest), "action": "move",
        }])
        pic = self.make_file("photo.jpg")
        self.handle(pic)
        self.assertTrue((dest / "photo_1.jpg").exists())
        self.assertEqual((dest / "photo.jpg").read_bytes(), b"old")

    def test_subfolder_file_is_ignored(self):
        sub = self.watch / "sub"
        sub.mkdir()
        dest = self.root / "pics"
        self.write_rules([{
            "name": "Images", "extensions": [".jpg"],
            "destinationPath": str(dest), "action": "move",
        }])
        nested = sub / "photo.jpg"
        nested.write_bytes(b"x")
        self.handle(nested)
        self.assertTrue(nested.exists())
        self.assertFalse((dest / "photo.jpg").exists())

    def test_vanished_file_is_skipped_not_moved(self):
        # Regression: wait_for_file_ready used to return True even for
        # a file that had disappeared, so _handle then tried to move it.
        dest = self.root / "pics"
        self.write_rules([{
            "name": "Images", "extensions": [".jpg"],
            "destinationPath": str(dest), "action": "move",
        }])
        pic = self.make_file("photo.jpg")
        pic.unlink()
        self.handle(pic)  # must not raise
        self.assertFalse((dest / "photo.jpg").exists())


class NormalizeRuleCase(unittest.TestCase):
    def test_string_extensions_wrapped(self):
        rule = fw.normalize_rule({
            "name": "One", "extensions": ".jpg",
            "destinationPath": "/tmp/x", "action": "move",
        })
        self.assertEqual(rule["extensions"], [".jpg"])

    def test_extensions_lowercased(self):
        rule = fw.normalize_rule({
            "name": "Caps", "extensions": [".JPG", " .PNG "],
            "destinationPath": "/tmp/x",
        })
        self.assertEqual(rule["extensions"], [".jpg", ".png"])
        self.assertEqual(rule["action"], "move")  # default

    def test_bad_max_size_rejected(self):
        self.assertIsNone(fw.normalize_rule({
            "name": "Bad", "extensions": [".jpg"],
            "maxSizeMB": "abc", "destinationPath": "/tmp/x",
        }))
        self.assertIsNone(fw.normalize_rule({
            "name": "Bad", "extensions": [".jpg"],
            "maxSizeMB": None, "destinationPath": "/tmp/x",
        }))

    def test_non_dict_rule_rejected(self):
        self.assertIsNone(fw.normalize_rule("just a string"))
        self.assertIsNone(fw.normalize_rule(42))

    def test_non_string_extensions_rejected(self):
        self.assertIsNone(fw.normalize_rule({
            "name": "Bad", "extensions": [".jpg", 7],
            "destinationPath": "/tmp/x",
        }))

    def test_unknown_action_rejected(self):
        self.assertIsNone(fw.normalize_rule({
            "name": "Bad", "extensions": [".jpg"],
            "destinationPath": "/tmp/x", "action": "teleport",
        }))


class WaitForReadyCase(unittest.TestCase):
    def test_stable_file_is_ready(self):
        with tempfile.NamedTemporaryFile(delete=False) as f:
            f.write(b"x")
            path = f.name
        try:
            self.assertTrue(fw.wait_for_file_ready(path))
        finally:
            os.unlink(path)

    def test_vanished_file_is_not_ready(self):
        with tempfile.NamedTemporaryFile(delete=False) as f:
            path = f.name
        os.unlink(path)
        self.assertFalse(fw.wait_for_file_ready(path))

    def test_still_growing_file_is_not_ready(self):
        with mock.patch("os.path.getsize", side_effect=[10, 20, 30, 40]):
            self.assertFalse(fw.wait_for_file_ready("/fake/file", retries=3, delay=0))


class SchedulerWiringCase(unittest.TestCase):
    def test_scheduler_compiles(self):
        # Regression: `global _running` sat after `while _running:` in
        # command_listener, so scheduler.py did not compile at all.
        py_compile.compile(str(PYTHON_DIR / "scheduler.py"), doraise=True)

    def test_requirements_lists_schedule(self):
        # Regression: scheduler.py imports `schedule`, but
        # requirements.txt never listed it, so the scheduler crashed
        # with ModuleNotFoundError after `pip install -r requirements.txt`.
        reqs = (PYTHON_DIR / "requirements.txt").read_text(encoding="utf-8")
        self.assertTrue(
            any(line.strip().startswith("schedule") for line in reqs.splitlines()),
            "requirements.txt must list the schedule package",
        )
        self.assertTrue(
            any(line.strip().startswith("watchdog") for line in reqs.splitlines()),
        )


if __name__ == "__main__":
    unittest.main()

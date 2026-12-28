"""Run with: python -m unittest discover collector"""

import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

import collector

NOW = 1_798_000_000
RESET = NOW + 6480


def status(session=None, week=None, resets_at=RESET):
    limits = {}
    if session is not None:
        limits["five_hour"] = {"used_percentage": session, "resets_at": resets_at}
    if week is not None:
        limits["seven_day"] = {"used_percentage": week, "resets_at": NOW + 300_000}
    return {"rate_limits": limits}


class CollectorTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.file = Path(folder.name) / "new" / "readings.jsonl"
        patch = mock.patch.object(collector, "FILE", self.file)
        patch.start()
        self.addCleanup(patch.stop)

    def run_collector(self, data, now=NOW):
        stdin = mock.Mock(buffer=io.BytesIO(json.dumps(data).encode()))
        out = io.StringIO()
        with mock.patch("sys.stdin", stdin), mock.patch("time.time", return_value=now), redirect_stdout(out):
            collector.main()
        return out.getvalue().strip()

    def used(self):
        return [json.loads(line)["used"] for line in self.file.read_text().splitlines()]

    def test_records_both_limits(self):
        self.assertEqual(self.run_collector(status(78, 41)), "Session 78% (1h48m) | Week 41% (3d11h)")
        first = json.loads(self.file.read_text().splitlines()[0])
        self.assertEqual(first, {"t": NOW, "provider": "claude", "limit": "session",
                                 "used": 78, "resets_at": RESET, "window": 18000})

    def test_no_limits_writes_nothing(self):
        for data in ({}, {"rate_limits": None}, {"rate_limits": {"five_hour": None}}):
            self.assertEqual(self.run_collector(data), "Usage limits: no data yet")
        self.assertFalse(self.file.exists())

    def test_missing_limits_show_last_known(self):
        self.run_collector(status(50))
        self.assertEqual(self.run_collector({}), "Session 50% (1h48m)")

    def test_unchanged_value_is_repeated_only_after_five_minutes(self):
        self.run_collector(status(50))
        self.run_collector(status(50), NOW + 299)
        self.assertEqual(self.used(), [50])
        self.run_collector(status(50), NOW + 300)
        self.assertEqual(self.used(), [50, 50])

    def test_lower_value_in_same_window_is_ignored(self):
        self.run_collector(status(50))
        self.assertEqual(self.run_collector(status(40), NOW + 600), "Session 50% (1h38m)")
        self.assertEqual(self.used(), [50])

    def test_new_window_is_accepted_and_old_one_ignored(self):
        self.run_collector(status(90))
        self.run_collector(status(2, resets_at=RESET + 18000))
        self.run_collector(status(95))
        self.assertEqual(self.used(), [90, 2])

    def test_expired_window_is_ignored(self):
        self.run_collector(status(50, resets_at=NOW))
        self.assertFalse(self.file.exists())

    def test_cut_off_line_does_not_damage_the_next(self):
        self.run_collector(status(50))
        with open(self.file, "ab") as f:
            f.write(b'{"t":17980')
        self.run_collector(status(60))
        lines = self.file.read_text().splitlines()
        self.assertEqual(json.loads(lines[-1])["used"], 60)
        self.assertEqual(len(lines), 3)


class ConnectTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.settings = Path(folder.name) / "claude" / "settings.json"
        self.backup = self.settings.with_name("settings.json.before-ai-session-limit-viewer")
        patch = mock.patch.dict("os.environ", CLAUDE_CONFIG_DIR=str(self.settings.parent))
        patch.start()
        self.addCleanup(patch.stop)

    def connect(self, before=None, answer=None):
        if before is not None:
            self.settings.parent.mkdir(exist_ok=True)
            self.settings.write_text(before, encoding="utf-8")
        reply = mock.Mock(side_effect=EOFError if answer is None else [answer])
        with mock.patch("builtins.input", reply), redirect_stdout(io.StringIO()):
            return collector.connect("python")

    def disconnect(self):
        with redirect_stdout(io.StringIO()):
            return collector.disconnect()

    def command(self):
        return json.loads(self.settings.read_text(encoding="utf-8"))["statusLine"]["command"]

    def test_creates_settings_and_can_run_again(self):
        self.assertEqual(self.connect(), 0)
        self.assertEqual(self.command(), f'python "{Path(collector.__file__).absolute().as_posix()}"')
        first = self.settings.read_bytes()
        self.assertEqual(self.connect(), 0)
        self.assertEqual(self.settings.read_bytes(), first)
        self.assertFalse(self.backup.exists())

    def test_keeps_other_settings_and_a_backup(self):
        before = '{"model": "opus", "note": "a\u00e7\u00e3o", "hooks": {}}'
        self.assertEqual(self.connect(before), 0)
        self.assertEqual(self.backup.read_text(encoding="utf-8"), before)
        after = json.loads(self.settings.read_text(encoding="utf-8"))
        self.assertEqual(list(after), ["model", "note", "hooks", "statusLine"])
        del after["statusLine"]
        self.assertEqual(after, json.loads(before))

    def test_asks_before_replacing_another_status_line(self):
        before = '{"statusLine": {"type": "command", "command": "other"}}'
        for answer in (None, "", "n"):
            self.assertEqual(self.connect(before, answer), 3)
            self.assertEqual(self.settings.read_text(encoding="utf-8"), before)
        self.assertEqual(self.connect(before, "y"), 0)
        self.assertIn("collector.py", self.command())

    def test_replaces_a_moved_collector_without_asking(self):
        self.assertEqual(self.connect('{"statusLine": {"command": "python D:/old/collector.py"}}'), 0)
        self.assertNotIn("old", self.command())

    def test_disconnect_leaves_the_other_settings(self):
        before = {"model": "opus", "hooks": {}}
        self.connect(json.dumps(before))
        self.assertEqual(self.disconnect(), 0)
        self.assertEqual(json.loads(self.settings.read_text(encoding="utf-8")), before)
        self.assertFalse(self.backup.exists())

    def test_disconnect_puts_back_the_previous_status_line(self):
        before = {"statusLine": {"type": "command", "command": "other", "padding": 1}}
        self.connect(json.dumps(before), "y")
        self.assertEqual(self.disconnect(), 0)
        self.assertEqual(json.loads(self.settings.read_text(encoding="utf-8")), before)

    def test_disconnect_leaves_another_status_line(self):
        before = '{"statusLine": {"type": "command", "command": "other"}}'
        self.connect(before, "n")
        self.assertEqual(self.disconnect(), 0)
        self.assertEqual(self.settings.read_text(encoding="utf-8"), before)

    def test_disconnect_without_settings(self):
        self.assertEqual(self.disconnect(), 0)
        self.assertFalse(self.settings.exists())

    def test_leaves_damaged_settings_alone(self):
        for before in ('{"model": ', "[]"):
            self.assertEqual(self.connect(before), 1)
            self.assertEqual(self.disconnect(), 1)
            self.assertEqual(self.settings.read_text(encoding="utf-8"), before)


if __name__ == "__main__":
    unittest.main()

"""Claude Desktop preference sync tests."""

import importlib.util
import json
import os
import socket
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "claude-desktop-settings.py"
sys.path.insert(0, str(SCRIPT.parent))
spec = importlib.util.spec_from_file_location("claude_desktop_settings", SCRIPT)
settings = importlib.util.module_from_spec(spec)
spec.loader.exec_module(settings)


class ClaudeDesktopSettings(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.config_dir = self.root / "Claude"
        self.config_file = self.config_dir / "claude_desktop_config.json"
        self.repo_file = self.root / "repo/preferences.json"
        self.base_file = self.root / "state/base.json"

    def sync(self):
        return settings.sync(self.config_dir, self.repo_file, self.base_file)

    def set_app(self, **preferences):
        settings.write(self.config_file, {"preferences": preferences, "mcpServers": {"kept": {}}})

    def set_repo(self, **preferences):
        settings.write(self.repo_file, preferences)

    def app(self):
        return json.loads(self.config_file.read_text())["preferences"]

    def repo(self):
        return json.loads(self.repo_file.read_text())

    def test_captures_only_portable_keys(self):
        self.set_app(
            notificationSound="none",
            remoteToolsDeviceName="cat",
            bypassPermissionsModeEnabled=True,
        )
        self.assertEqual(self.sync(), ["captured notificationSound"])
        self.assertEqual(self.repo(), {"notificationSound": "none"})

    def test_first_sync_applies_the_repo_and_keeps_the_rest(self):
        self.set_app(notificationSound="system", remoteToolsDeviceName="cat")
        self.set_repo(notificationSound="none", ccNewTaskPrompt="here")
        self.sync()
        self.assertEqual(
            self.app(),
            {"notificationSound": "none", "remoteToolsDeviceName": "cat", "ccNewTaskPrompt": "here"},
        )
        self.assertIn("mcpServers", json.loads(self.config_file.read_text()))

    def test_fresh_machine_without_a_config(self):
        self.set_repo(notificationSound="none")
        self.assertEqual(self.sync(), ["applied notificationSound"])
        self.assertEqual(self.app(), {"notificationSound": "none"})

    def test_each_side_moves_what_it_changed(self):
        self.set_app(notificationSound="none", ccNewTaskPrompt="ask")
        self.sync()
        self.set_app(notificationSound="system", ccNewTaskPrompt="ask")
        self.set_repo(notificationSound="none", ccNewTaskPrompt="here")
        self.assertEqual(self.sync(), ["captured notificationSound", "applied ccNewTaskPrompt"])
        self.assertEqual(self.app(), self.repo())
        self.assertEqual(self.sync(), [])

    def test_a_key_returned_to_its_default_leaves_the_repo(self):
        self.set_app(notificationSound="none")
        self.sync()
        self.set_app()
        self.assertEqual(self.sync(), ["captured notificationSound"])
        self.assertEqual(self.repo(), {})

    def test_waits_for_a_running_app(self):
        self.set_app()
        self.sync()
        self.set_repo(notificationSound="none")
        lock = self.config_dir / "SingletonLock"
        lock.symlink_to(f"{socket.gethostname()}-{os.getpid()}")
        for _ in range(2):
            self.assertIn("PENDING notificationSound", self.sync()[0])
            self.assertEqual(self.app(), {})
            self.assertEqual(self.repo(), {"notificationSound": "none"})
        lock.unlink()
        self.assertEqual(self.sync(), ["applied notificationSound"])
        self.assertEqual(self.app(), {"notificationSound": "none"})


if __name__ == "__main__":
    unittest.main()

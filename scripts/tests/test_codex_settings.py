"""Codex settings sync tests.

Run with `uv run --with tomlkit python -m unittest scripts/tests/test_codex_settings.py`.
"""

import importlib.util
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SCRIPTS))
spec = importlib.util.spec_from_file_location("codex_settings", SCRIPTS / "codex-settings.py")
codex = importlib.util.module_from_spec(spec)
spec.loader.exec_module(codex)

APP_STATE = """
[mcp_servers.node_repl]
command = "/usr/lib/chatgpt/node_repl"
"""


class CodexSettings(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.config_file = self.root / "codex/config.toml"
        self.repo_file = self.root / "repo/config.toml"
        self.base_file = self.root / "state/base.toml"

    def sync(self):
        return codex.sync(self.config_file, self.repo_file, self.base_file)

    def put(self, file, text):
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)

    def load(self, file):
        return tomllib.loads(file.read_text())

    def test_captures_only_shared_keys(self):
        self.put(self.config_file, f'model = "a"\n{APP_STATE}')
        self.assertEqual(self.sync(), ["captured model"])
        self.assertEqual(self.load(self.repo_file), {"model": "a"})

    def test_first_sync_applies_the_repo_and_keeps_the_rest(self):
        self.put(self.config_file, f'model = "a"\n{APP_STATE}')
        self.put(self.repo_file, 'model = "b"\n\n[realtime]\nvoice = "maple"\n')
        self.assertEqual(self.sync(), ["applied model", "applied realtime.voice"])
        config = self.load(self.config_file)
        self.assertEqual(config["model"], "b")
        self.assertEqual(config["realtime"], {"voice": "maple"})
        self.assertIn("node_repl", config["mcp_servers"])

    def test_fresh_machine_without_a_config(self):
        self.put(self.repo_file, '[projects."/a.b"]\ntrust_level = "trusted"\n')
        self.assertEqual(self.sync(), ["applied projects./a.b.trust_level"])
        self.assertEqual(self.config_file.read_text(), self.repo_file.read_text())

    def test_replaces_a_link_to_a_removed_file(self):
        self.config_file.parent.mkdir(parents=True)
        self.config_file.symlink_to(self.root / "removed.toml")
        self.put(self.repo_file, 'model = "a"\n')
        self.sync()
        self.assertFalse(self.config_file.is_symlink())
        self.assertEqual(self.load(self.config_file), {"model": "a"})

    def test_each_side_moves_what_it_changed(self):
        self.put(self.config_file, 'model = "a"\nmodel_reasoning_effort = "low"\n')
        self.sync()
        self.put(self.config_file, 'model = "b"\nmodel_reasoning_effort = "low"\n')
        self.put(self.repo_file, 'model = "a"\nmodel_reasoning_effort = "high"\n')
        self.assertEqual(self.sync(), ["captured model", "applied model_reasoning_effort"])
        self.assertEqual(self.load(self.config_file), self.load(self.repo_file))
        self.assertEqual(self.sync(), [])

    def test_a_removed_key_takes_its_empty_tables(self):
        self.put(self.config_file, f'[projects."/a"]\ntrust_level = "trusted"\n{APP_STATE}')
        self.sync()
        self.put(self.repo_file, "")
        self.assertEqual(self.sync(), ["applied projects./a.trust_level"])
        self.assertEqual(list(self.load(self.config_file)), ["mcp_servers"])


if __name__ == "__main__":
    unittest.main()

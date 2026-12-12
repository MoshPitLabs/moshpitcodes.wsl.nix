import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "modules/home/coding-agents/mutable-json.py"


class AgentSettings(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name)
        self.target = self.home / "agent.json"
        self.defaults = self.home / "defaults.json"

    def activate(self, settings, check=True):
        self.defaults.write_text(json.dumps(settings))
        return subprocess.run(
            [sys.executable, SCRIPT, self.target.name, self.defaults],
            env={**os.environ, "HOME": str(self.home), "XDG_STATE_HOME": str(self.home / "state")},
            check=check,
            capture_output=True,
        )

    def test_rebuild(self):
        self.activate({"mcpServers": {"old": {"url": "old"}}, "plugin": ["old"]})
        self.assertEqual(self.target.stat().st_mode & 0o777, 0o600)
        self.target.write_text(json.dumps({
            "mcpServers": {"old": {"extra": True}, "personal": {"url": "mine"}},
            "plugin": ["old", "mine"],
            "permissions": {"allow": ["extra"]},
            "model": "personal",
        }))
        desired = {"mcpServers": {"new": {"url": "new"}}, "plugin": ["new"],
                   "permissions": {"allow": ["Read"]}}
        self.activate(desired)
        self.activate(desired)
        result = json.loads(self.target.read_text())
        self.assertEqual(result["mcpServers"], {"new": {"url": "new"}, "personal": {"url": "mine"}})
        self.assertEqual(result["plugin"], ["new", "mine"])
        self.assertEqual(result["permissions"], {"allow": ["Read"]})
        self.assertEqual(result["model"], "personal")
        self.activate({})
        self.assertEqual(json.loads(self.target.read_text())["plugin"], ["mine"])

    def test_invalid_settings_are_untouched(self):
        for data in ("{", "[]", "", "null"):
            self.target.write_text(data)
            self.assertNotEqual(self.activate({}, check=False).returncode, 0)
            self.assertEqual(self.target.read_text(), data)

    def test_unrelated_symlink_is_untouched(self):
        self.target.symlink_to(self.home / "other")
        self.assertNotEqual(self.activate({}, check=False).returncode, 0)
        self.assertTrue(self.target.is_symlink())


if __name__ == "__main__":
    unittest.main()

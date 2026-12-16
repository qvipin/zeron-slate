"""Exercise the launcher without changing a real Zeron installation."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from installer import install

SERVER = """
import json
from pathlib import Path
import sys
log = Path(__file__).with_suffix(".log")
for line in sys.stdin:
    req = json.loads(line)
    if req['method'] == 'notifications/initialized':
        continue
    if req['method'] == 'initialize':
        result = {'protocolVersion': req['params']['protocolVersion']}
    else:
        params = req['params']
        assert req['method'] == 'tools/call'
        assert Path(params['arguments']['path']).is_absolute()
        with log.open('a') as f:
            f.write(params['name'] + '\\n')
        bad = params['name'] == 'import_template' and log.with_suffix('.fail').exists()
        result = {'isError':bad, 'content':[{'type':'text','text':'already installed' if bad else 'waiting'}]}
    print(json.dumps({'jsonrpc':'2.0', 'method':'notifications/test'}), flush=True)
    print(json.dumps({'jsonrpc':'2.0', 'id':req['id'], 'result':result}), flush=True)
"""


class InstallerTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Slate test ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.server = self.root / "server.py"
        self.server.write_text(SERVER)
        hashes = {}
        for name, (filename, _) in install.PACKAGES.items():
            data = json.dumps({"manifest": {"id": name, "name": name, "signature": {"key": "sample"}, "version":"1"}}).encode()
            (self.root / filename).write_bytes(data)
            hashes[filename] = hashlib.sha256(data).hexdigest()
        (self.root / "packages.json").write_text(json.dumps(hashes))

    def run_setup(self, *args):
        import subprocess
        import sys
        popen = subprocess.Popen

        def launch(command, **kwargs):
            self.assertEqual(command, ["zeron", "mcp"])
            return popen([sys.executable, str(self.server)], **kwargs)

        with patch.object(install, "ROOT", self.root), patch.object(install, "executable", return_value="zeron"), \
             patch.object(subprocess, "Popen", side_effect=launch), patch.object(sys, "argv", ["install.py", *args]):
            install.main()

    def test_both_packages(self):
        self.run_setup()
        self.assertEqual(self.server.with_suffix(".log").read_text().splitlines(), ["import_template", "install_plugin"])

    def test_one_package(self):
        self.run_setup("--only", "github-slate")
        self.assertEqual(self.server.with_suffix(".log").read_text().splitlines(), ["install_plugin"])

    def test_partial_install(self):
        self.server.with_suffix(".fail").touch()
        with self.assertRaisesRegex(RuntimeError, "already installed"):
            self.run_setup()
        self.assertIn("install_plugin", self.server.with_suffix(".log").read_text())

    def test_preflight(self):
        self.run_setup("--check")
        (self.root / "github-slate.zeron-plugin").write_bytes(b"corrupt")
        with self.assertRaisesRegex(ValueError, "checksum"):
            self.run_setup()
        self.assertFalse(self.server.with_suffix(".log").exists())


if __name__ == "__main__":
    unittest.main()

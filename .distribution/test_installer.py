"""Exercise the launcher without changing a real Zeron installation."""
import base64
import hashlib
import os
import subprocess
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from installer import install
import build
import standalone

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
        if params["name"] in ("list_templates", "list_plugins"):
            assert params["arguments"] == {}
        elif "url" in params["arguments"]:
            assert params["arguments"] == {"url": "https://github.com/qvipin/zeron-slate/releases/latest"}
        else:
            assert Path(params['arguments']['path']).is_absolute()
        with log.open('a') as f:
            f.write(params['name'] + '\\n')
        bad = params['name'] == 'import_template' and log.with_suffix('.fail').exists()
        result = {'isError':bad, 'content':[{'type':'text','text':'already installed' if bad else 'waiting'}]}
        if params["name"].startswith("list_"):
            data = {"templates": [], "plugins": [], "pending": []}
            if log.with_suffix(".existing").exists():
                data["templates"] = [{"id":"slate","status":"ok"}]
                data["plugins"] = [{"id":"github-slate","status":"off"}]
            if log.with_suffix(".pending").exists():
                data["pending"] = [{"id":"slate"}]
            result["structuredContent"] = data
        else:
            result["structuredContent"] = {"needs_consent":True}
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


    def run_script(self, *args, state=None):
        # Run exactly what is piped into sh, in a directory with no bundle.
        shell = self.root / "install.sh"
        standalone.build(shell)
        shim = self.root / ".zeron" / "cli-shim" / "zeron"
        shim.parent.mkdir(parents=True)
        shim.write_text("#!/usr/bin/env python3\n" + SERVER)
        shim.chmod(0o755)
        if state:
            shim.with_suffix(state).touch()
        result = subprocess.run(
            ["sh", "-s", "--", *args], input=shell.read_text(), text=True,
            cwd=shim.parent, capture_output=True, timeout=10,
            env={**os.environ, "HOME": str(self.root)},
        )
        log = shim.with_suffix(".log")
        return result, log.read_text().splitlines() if log.exists() else []

    def test_online(self):
        run, calls = self.run_script()
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls, ["list_templates", "list_plugins", "import_template", "install_plugin"])
        self.assertIn("waiting for approval", run.stdout)
        self.assertIn("runs plugins as trusted code", run.stdout)
        self.assertNotIn("Review permissions", run.stdout)

    def test_online_plan_is_read_only(self):
        run, calls = self.run_script("--check")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls, ["list_templates", "list_plugins"])
        self.assertIn("Would install slate", run.stdout)

    def test_existing_installs_are_left_alone(self):
        run, calls = self.run_script(state=".existing")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls, ["list_templates", "list_plugins"])
        self.assertIn("already present", run.stdout)

    def test_pending_template_does_not_block_plugin(self):
        run, calls = self.run_script(state=".pending")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls, ["list_templates", "list_plugins", "install_plugin"])

    def test_online_only_template(self):
        run, calls = self.run_script("--only", "slate")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls, ["list_templates", "import_template"])
        self.assertNotIn("GitHub (Slate)", run.stdout)

    def test_invalid_option_never_runs_zeron(self):
        run, calls = self.run_script("--only", "other")
        self.assertNotEqual(run.returncode, 0)
        self.assertEqual(calls, [])

    def test_failed_template_reports_partial_install(self):
        run, calls = self.run_script(state=".fail")
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("already installed", run.stderr)
        self.assertIn("install_plugin", calls)

    def test_bundle_rejects_an_export_targeting_another_zeron_version(self):
        source = self.root / "zeron-template.json"
        template = {"id": "slate", "version": "1.2.0", "zeron_version": "0.3.33"}
        source.write_text(json.dumps(template))
        manifest = dict(template, signature={"sig": "example"})
        package = {"format": "zeron-template:v1", "manifest": manifest}
        self.assertEqual(build.check_export(json.dumps(package), source, "template"), "1.2.0")
        manifest["zeron_version"] = "0.3.32"
        with self.assertRaisesRegex(ValueError, "Export slate"):
            build.check_export(json.dumps(package), source, "template")

    def test_bundle_rejects_an_old_plugin_even_if_the_version_matches(self):
        folder = self.root / "github-slate"
        folder.mkdir()
        source = folder / "zeron-plugin.json"
        manifest = {"id": "github-slate", "version": "0.2.4", "signature": {"sig": "example"}}
        source.write_text(json.dumps(manifest))
        watch = folder / "watch.luau"
        watch.write_bytes(b"zeron.command {}")
        package = {"format": "zeron-plugin:v1", "manifest": manifest,
                   "files": {"watch.luau": base64.b64encode(watch.read_bytes()).decode("ascii")}}
        self.assertEqual(build.check_export(json.dumps(package), source, "plugin"), "0.2.4")
        watch.write_bytes(b"ui.command {}")
        with self.assertRaisesRegex(ValueError, "source files"):
            build.check_export(json.dumps(package), source, "plugin")
        manifest["signature"]["sig"] = "another"
        with self.assertRaisesRegex(ValueError, "manifest"):
            build.check_export(json.dumps(package), source, "plugin")


if __name__ == "__main__":
    unittest.main()

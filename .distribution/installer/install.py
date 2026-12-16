"""Submit the bundled Slate and GitHub packages to Zeron's own installer."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import threading

ROOT = Path(__file__).resolve().parent
PACKAGES = {
    "slate": ("slate.zeron-template", "import_template"),
    "github-slate": ("github-slate.zeron-plugin", "install_plugin"),
}


def check(root, selected):
    hashes = json.loads((root / "packages.json").read_text(encoding="utf-8"))
    for name in selected:
        filename, _ = PACKAGES[name]
        data = (root / filename).read_bytes()
        if hashlib.sha256(data).hexdigest() != hashes[filename]:
            raise ValueError(f"{filename} failed its checksum. Download the release again.")
        manifest = json.loads(data)["manifest"]
        if manifest["id"] != name or not manifest.get("signature"):
            raise ValueError(f"Expected a signed {name} package.")
        print(f"{manifest['name']} {manifest['version']}")


def executable():
    for binary in (Path.home() / ".zeron/cli-shim/zeron",
                   Path("/Applications/Zeron.app/Contents/MacOS/Zeron Engine")):
        if binary.is_file():
            return str(binary)
    return shutil.which("zeron")


def submit(exe, root, selected):
    # Use documented MCP tools. Only Zeron verifies signatures and asks for consent.
    process = subprocess.Popen([exe, "mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               text=True, encoding="utf-8")
    timer = threading.Timer(90, process.kill)
    timer.start()

    def call(method, params, number=None):
        packet = {"jsonrpc": "2.0", "method": method, "params": params}
        if number is not None:
            packet["id"] = number
        process.stdin.write(json.dumps(packet) + "\n")
        process.stdin.flush()
        if number is None:
            return
        for line in process.stdout:
            reply = json.loads(line)
            if reply.get("id") != number:
                continue
            if "error" in reply:
                raise RuntimeError(reply["error"]["message"])
            result = reply["result"]
            if result.get("isError"):
                raise RuntimeError(result["content"][0]["text"])
            return result
        raise RuntimeError("Zeron stopped responding. Check Settings before retrying.")

    try:
        call("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                            "clientInfo": {"name": "slate-installer", "version": "1.0"}}, 1)
        call("notifications/initialized", {})
        failed = []
        for number, name in enumerate(selected, 2):
            filename, tool = PACKAGES[name]
            try:
                call("tools/call", {"name": tool, "arguments": {"path": str(root / filename)}}, number)
            except RuntimeError as error:
                failed.append(f"{name} — {error}")
                continue
            print(f"{name} submitted. Review it in Zeron.")
        if failed:
            raise RuntimeError("\n".join(failed))
    finally:
        timer.cancel()
        process.stdin.close()
        try:
            process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        process.stdout.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check the files without running Zeron")
    parser.add_argument("--only", choices=PACKAGES, help="Install just one component")
    args = parser.parse_args()
    selected = [args.only] if args.only else list(PACKAGES)
    check(ROOT, selected)
    if args.check:
        print("Checksums match. Zeron checks the signatures during installation.")
        return
    exe = executable()
    if not exe:
        raise RuntimeError("Open Zeron and enable its CLI, or install the two files in Settings.")
    print("Review each request in the open Zeron window and keep Slate if you like the preview.")
    if "github-slate" in selected:
        print("GitHub (Slate) requests GitHub, git and gh access. Use only one GitHub plugin at a time.")
    submit(exe, ROOT, selected)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        sys.exit(f"Setup could not finish. {error}\nSee README.txt for manual installation.")

"""Install Slate and GitHub (Slate) through Zeron."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import threading

RELEASE = "https://github.com/qvipin/zeron-slate/releases/latest"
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
        if binary.is_file() and os.access(binary, os.X_OK):
            return str(binary)
    return shutil.which("zeron")


def online_plan(call, selected):
    """Leave local checkouts, pending requests and existing installs alone."""
    plan = []
    for name in selected:
        group = "templates" if name == "slate" else "plugins"
        result = call("list_" + group, {})
        if not isinstance(result.get(group), list):
            raise RuntimeError(f"Could not check installed {group}. Update Zeron and retry.")
        existing = next((row for row in result[group] if row.get("id") == name), None)
        if existing:
            state = existing.get("status", "installed")
            print(f"{name} already present ({state}). Manage it in Settings → {group.title()}.")
        elif any(row.get("id") == name for row in result.get("pending", [])):
            print(f"{name} is already waiting for approval in Zeron.")
        else:
            plan.append(name)
    return plan


def submit(exe, root, selected, *, online=False, dry_run=False):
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

    sequence = 1

    def tool_call(name, arguments):
        nonlocal sequence
        sequence += 1
        result = call("tools/call", {"name": name, "arguments": arguments}, sequence)
        return result.get("structuredContent", {})

    try:
        call("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                            "clientInfo": {"name": "slate-installer", "version": "1.0"}}, 1)
        call("notifications/initialized", {})
        if online:
            selected = online_plan(tool_call, selected)
        if dry_run:
            for name in selected:
                print(f"Would install {name} from {RELEASE}")
            print("Check complete. No changes made.")
            return
        failed = {}
        if "github-slate" in selected:
            print("Zeron 0.3.39 runs plugins as trusted code. Check the signer before accepting GitHub (Slate).")
            print("It uses GitHub, the network, your clipboard, git and gh.")
        for name in selected:
            filename, tool = PACKAGES[name]
            source = {"url": RELEASE} if online else {"path": str(root / filename)}
            print(f"Requesting {name}…", flush=True)
            try:
                reply = tool_call(tool, source)
            except RuntimeError as error:
                failed[name] = str(error)
                continue
            if reply.get("needs_consent") or reply.get("waiting"):
                print(f"{name} is waiting for approval in Zeron.")
            else:
                print(f"{name} submitted. Check Settings in Zeron.")
        if "slate" in selected and "slate" not in failed:
            print("Choose Keep on the Slate preview to use it.")
        if "github-slate" in selected and "github-slate" not in failed:
            print("Turn off built-in GitHub before enabling GitHub (Slate) in Settings → Plugins.")
        if failed:
            raise RuntimeError("\n".join(f"{name} — {reason}" for name, reason in failed.items()))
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
    parser = argparse.ArgumentParser(prog="install.sh" if sys.argv[0] == "-" else None, description=__doc__)
    parser.add_argument("--online", action="store_true", help="Ask Zeron for the latest release")
    parser.add_argument("--check", action="store_true", help="Preview installation or verify bundled files")
    parser.add_argument("--only", choices=PACKAGES, help="Install just one component")
    args = parser.parse_args()
    selected = [args.only] if args.only else list(PACKAGES)
    if not args.online:
        check(ROOT, selected)
        if args.check:
            print("Checksums match. Zeron checks the signatures during installation.")
            return
    exe = executable()
    if not exe:
        raise RuntimeError("Open Zeron and enable its CLI, or install the two files in Settings.")
    submit(exe, ROOT, selected, online=args.online, dry_run=args.check)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        sys.exit(f"Setup could not finish. {error}\nManual installation: {RELEASE}")

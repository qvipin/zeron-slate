"""Build a portable installer from Zeron's two signed exports."""
import base64
import hashlib
import json
from pathlib import Path
import sys
import zipfile


def check_export(data, source, kind):
    """Check for stale or mixed exports. Zeron verifies the signatures at install."""
    package = json.loads(data)
    manifest = package["manifest"]
    signature = manifest.get("signature", {})
    if package.get("format") != f"zeron-{kind}:v1" or not signature.get("sig"):
        raise ValueError(f"Expected a signed Zeron {kind} export.")
    expected = json.loads(source.read_bytes())
    fields = ("id", "version", "zeron_version") if kind == "template" else ("id", "version")
    if any(manifest.get(key) != expected[key] for key in fields):
        raise ValueError(f"Export {expected['id']} {expected['version']} from this checkout.")
    if kind == "plugin":
        if manifest != expected:
            raise ValueError("The plugin manifest differs from the signed export.")
        files = {
            p.relative_to(source.parent).as_posix(): p.read_bytes()
            for p in source.parent.rglob("*")
            if p.is_file() and p != source and not p.name.startswith(".")
        }
        if package["files"] != {k: base64.b64encode(v).decode("ascii") for k, v in files.items()}:
            raise ValueError("The plugin export differs from the source files.")
    return manifest["version"]


def build(template, plugin, output):
    root = Path(__file__).resolve().parent
    files = {"slate.zeron-template": template.read_bytes(), "github-slate.zeron-plugin": plugin.read_bytes()}
    version = check_export(files["slate.zeron-template"], root.parent / "zeron-template.json", "template")
    check_export(files["github-slate.zeron-plugin"], root / "github-slate/zeron-plugin.json", "plugin")
    folder = f"Slate-{version}"
    hashes = {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as bundle:
        for path in sorted((root / "installer").iterdir()):
            if path.is_file() and not path.name.startswith("."):
                bundle.write(path, f"{folder}/{path.name}")
        for name, data in files.items():
            bundle.writestr(f"{folder}/{name}", data)
        bundle.write(root.parent / "LICENSE", f"{folder}/LICENSE")
        bundle.writestr(f"{folder}/packages.json", json.dumps(hashes, indent=2) + "\n")


if __name__ == "__main__":
    build(*map(Path, sys.argv[1:]))

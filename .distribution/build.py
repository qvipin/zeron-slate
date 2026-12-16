"""Build a portable installer from Zeron's two signed exports."""
import hashlib
import json
from pathlib import Path
import sys
import zipfile

root = Path(__file__).resolve().parent
template, plugin, output = map(Path, sys.argv[1:])
version = json.loads((root.parent / "zeron-template.json").read_text())["version"]
folder = f"Slate-{version}"
files = {"slate.zeron-template": template, "github-slate.zeron-plugin": plugin}
hashes = {name: hashlib.sha256(path.read_bytes()).hexdigest() for name, path in files.items()}
with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as bundle:
    for path in sorted((root / "installer").iterdir()):
        if path.is_file() and not path.name.startswith("."):
            bundle.write(path, f"{folder}/{path.name}")
    for name, path in files.items():
        bundle.write(path, f"{folder}/{name}")
    bundle.write(root.parent / "LICENSE", f"{folder}/LICENSE")
    bundle.writestr(f"{folder}/packages.json", json.dumps(hashes, indent=2) + "\n")

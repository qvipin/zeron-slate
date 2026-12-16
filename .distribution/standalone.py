"""Build a self-contained install.sh from the same installer as the ZIP."""
from pathlib import Path
import sys


def build(output):
    source = (Path(__file__).parent / "installer" / "install.py").read_text(encoding="utf-8")
    # Parse the entire function before running it, including when piped into sh.
    wrapper = """#!/bin/sh
# Slate for Zeron. Run with --check to preview or --only slate to skip GitHub.
install_slate() {
    if ! command -v python3 >/dev/null 2>&1; then
        echo 'Slate setup requires Python 3.8+. Manual install: https://github.com/qvipin/zeron-slate/releases/latest' >&2
        return 1
    fi
    python3 -I -X utf8 - --online "$@" <<'SLATE_INSTALLER_PY'
""" + source + """SLATE_INSTALLER_PY
}
install_slate "$@"
"""
    output.write_bytes(wrapper.encode("utf-8"))
    output.chmod(0o755)


if __name__ == "__main__":
    build(Path(sys.argv[1]))

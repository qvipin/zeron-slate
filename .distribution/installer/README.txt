SLATE FOR ZERON

Extract the entire folder and open Zeron 0.3.32. Leave it running.

On macOS open Install Slate.command. On Windows use Install Slate.cmd.
On Linux run python3 install.py from this folder. The launcher needs Python
3.8+ and the Zeron CLI. If the launcher is unavailable or blocked by your
system, use the manual steps below.

Review the two requests in Zeron. Check the signer and permissions before
accepting. Preview Slate and click Keep. In Settings → Plugins turn off the
built-in GitHub plugin before enabling GitHub (Slate). Keep only one enabled.
The viewer uses the same permissions as Zeron's GitHub plugin, including
GitHub, network, clipboard access, git and gh. Sign in to gh for private PRs.

MANUAL INSTALLATION

Settings → Templates → Install → choose slate.zeron-template.
Settings → Plugins → Install → choose github-slate.zeron-plugin.
If one component is already installed, install just the other file.

You can also run python3 install.py --only slate or
python3 install.py --only github-slate. Use --check to check file integrity.
This installer never approves permissions or disables other plugins.

To revert, select Zeron in Settings → Templates, disable GitHub (Slate)
and turn on the built-in GitHub plugin again.

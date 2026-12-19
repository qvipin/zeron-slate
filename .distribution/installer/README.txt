SLATE FOR ZERON

Extract the entire folder and open Zeron 0.3.33. Leave it running.

On macOS open Install Slate.command. On Windows use Install Slate.cmd.
On Linux run python3 install.py from this folder. The launcher needs Python
3.8+ and the Zeron CLI. If the launcher is unavailable or blocked by your
system, use the manual steps below.

Check the signer on each request. Preview Slate and click Keep.

Zeron 0.3.33 runs plugins as trusted code. Only install GitHub (Slate)
if you trust its publisher. It uses GitHub, the network, your clipboard,
git and gh. Sign in to gh for private pull requests and issues.
In Settings → Plugins turn off built-in GitHub before enabling GitHub (Slate).

MANUAL INSTALLATION

Settings → Templates → Install → choose slate.zeron-template.
Settings → Plugins → Install → choose github-slate.zeron-plugin.
If one component is already installed, install just the other file.

You can also run python3 install.py --only slate or
python3 install.py --only github-slate. Use --check to check file integrity.
You approve each install in Zeron and choose which plugins to enable.

To revert, select Zeron in Settings → Templates, disable GitHub (Slate)
and turn on the built-in GitHub plugin again.

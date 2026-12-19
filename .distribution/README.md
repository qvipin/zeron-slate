# Slate distribution

The [GitHub (Slate) plugin](github-slate) adapts Zeron's MIT-licensed GitHub plugin for Slate. Its Issues page uses the same GitHub CLI access as pull requests. The [root license](../LICENSE) covers both. The source lives outside the template overlay so the plugin can be reviewed, enabled and removed independently.

Zeron 0.3.33 runs plugins as trusted code and removes the desktop network guard. Check the signer and review the source before enabling a plugin. GitHub (Slate) uses GitHub, the network, your clipboard, `git` and `gh`. Its manifest retains the command and permission declarations used by Zeron's engine. Choose `--only slate` to install the template alone.

The [installer](installer) uses Python's standard library and the public Zeron MCP tools over standard input and output. It checks the bundle before submitting either package. Zeron verifies the signatures and handles consent. No shell profile edits, plugin toggles or template folder writes are needed.

## Building the standalone script

```sh
python3 -B .distribution/standalone.py install.sh
sh -n install.sh
```

The script embeds the [Python installer](installer/install.py) and runs it with `--online`. Zeron resolves the release URL for each missing component, checks the signature, and records the link for future update checks. Run `sh install.sh --check` to list what is missing without submitting either package. The tests run the script with a simulated CLI in a temporary home directory.

## Building the bundle

1. Export the active `slate` template and `github-slate` plugin with Zeron's `export_template` and `export_plugin` tools. If the plugin changed, update its version and commit its newly signed folder.
2. Run the following from the repository root, using your export paths. The build checks the exported versions against this checkout and rejects a plugin whose signed manifest differs from the bundled source.

```sh
python3 -B .distribution/test_installer.py
python3 .distribution/build.py path/to/slate.zeron-template path/to/github-slate.zeron-plugin Slate-Installer.zip
```

3. Extract the archive and run `python3 install.py --check` inside it. Attach `install.sh`, both individual packages and the installer ZIP to the same release. The standalone packages support manual installation without Python.

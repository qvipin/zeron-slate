# Slate distribution

The [GitHub (Slate) plugin](github-slate) adapts Zeron's MIT-licensed GitHub plugin for Slate. Its permission list is unchanged. The [root license](../LICENSE) covers both. The source lives outside the template overlay so the plugin can be reviewed, enabled and removed independently.

The [installer](installer) uses Python's standard library and the public Zeron MCP tools over standard input and output. It checks the bundle before submitting either package. Zeron verifies the signatures and handles consent. No shell profile edits, plugin toggles or template folder writes are needed.

## Building the bundle

1. Export the active `slate` template and `github-slate` plugin with Zeron's `export_template` and `export_plugin` tools. If the plugin changed, update its version and commit its newly signed folder.
2. Run the following from the repository root, using your export paths.

```sh
python3 -B .distribution/test_installer.py
python3 .distribution/build.py path/to/slate.zeron-template path/to/github-slate.zeron-plugin Slate-Installer.zip
```

3. Extract the archive and run `python3 install.py --check` inside it. Attach both individual packages and the installer ZIP to the same release. The standalone packages support manual installation without Python.

# Slate

![Slate in Zeron](preview.png)

Slate gives [Zeron](https://zeron.sh) a dark palette, a compact sidebar and two photographic wallpapers.

New chats open on **Black Sand** by default. In **Settings → Appearance → New chat → Wallpaper**, choose **Himalaya** for the original mountain view, **Image** for your own photo or **None** for a plain background.

## Install

Open Zeron 0.3.39 first. On macOS or Linux with Python 3.8+ and the Zeron CLI, run

```sh
curl -fsSL https://github.com/qvipin/zeron-slate/releases/latest/download/install.sh | sh
```

The [standalone script](https://github.com/qvipin/zeron-slate/releases/latest/download/install.sh) asks Zeron to fetch the latest signed template and GitHub (Slate) plugin. It skips existing and pending installs. For a preview, replace `| sh` with `| sh -s -- --check`. To install one component, use `| sh -s -- --only slate` or `| sh -s -- --only github-slate`.

Review the requests in Zeron and select **Keep** on the Slate preview. In **Settings → Plugins**, turn off the built-in GitHub plugin before enabling **GitHub (Slate)**. Zeron 0.3.39 runs plugins as trusted code. Check the publisher before enabling a plugin. GitHub (Slate) uses the network, clipboard, `gh` and `git`.

**[Download the ZIP](https://github.com/qvipin/zeron-slate/releases/latest/download/Slate-Installer.zip)** for Windows or offline setup. Extract the folder, open Zeron and run `Install Slate.cmd` on Windows, `Install Slate.command` on macOS or `python3 install.py` on Linux.

With GitHub (Slate), open **Issues** in the sidebar to search, filter, and read GitHub discussions. Select a project to look up an exact issue number like `#42`. Across repositories, Open and Closed show issues involving you. **Work on issue** opens an unsent draft with the issue link in the matching project, or without a project if there’s no matching checkout. Finish an existing new chat draft first. Issue actions are read-only on GitHub.

**Manual install** works without Python. In **Settings → Templates → Install**, paste this repository's link or select [slate.zeron-template](https://github.com/qvipin/zeron-slate/releases/latest/download/slate.zeron-template). For the optional GitHub plugin, use **Settings → Plugins → Install** with [github-slate.zeron-plugin](https://github.com/qvipin/zeron-slate/releases/latest/download/github-slate.zeron-plugin).

[Plugin source](.distribution/github-slate) · [Installer source and build instructions](.distribution)

Slate's colours apply unless you've picked a theme of your own. To switch to them, choose **Slate** in Settings → Themes.

Zeron checks the link for new versions and asks before updating.

## Reviewing edits

Click a filename to open its current contents. Click the chevron beside the line counts to inspect the patch Zeron recorded for that reply. **Review** opens the latest turn in Git Changes when the Git plugin is available.

The summary lists five files at first. Choose **Show more** for the rest. If a tool reports only a filename or counts, the row still appears without a diff control. Some Codex changes spanning multiple files or hunks have no recorded patch.

On macOS, **Settings → Appearance → Heavier text** changes text weight immediately. Slate uses the system font and starts with thin text. Press **⌘L** to focus the composer. When the browser page has keyboard focus, the shortcut selects its address bar.

## Keys and links

- **⌘⇧R** (Ctrl+Shift+R elsewhere) renames the chat in view. The name is ready to type over. When a browser tab has keyboard focus, the same keys reload its page. **⌘T** opens a new tab in the panel, whatever it shows. Change either in **Settings → Shortcuts**.
- Hold **⌘** (Ctrl elsewhere) and click a web link, pull request or local preview to open it in your default browser. A plain click still opens it in Zeron.
- Click a file link outside the chat’s project to see its full path before it opens. Scripts are shown in their folder and never run.

## When a chat stops

If a reply is cut off, the transcript says so and offers **Continue**. Chats that were working when the computer went to sleep are checked once it wakes. Any that ended are asked to go on, up to three times in a row. A closed lid still puts the computer to sleep.

The panel remembers its tabs for each chat and reopens on the one you left, including after a restart. Terminals aren’t kept.

## Sidebar and chat groups

- Press **⌥⌘G** on macOS or **Ctrl+Alt+G** elsewhere to create a group. The **+** beside a group starts a chat there after you choose a project. In a new draft, **Work in → Add to group** lets you choose a folder before sending.
- Choose **Custom order** in the sidebar view menu to arrange pinned groups and pinned chats together. The mixed order stays on this device. Switching to **Recent activity** keeps your earlier pin order.
- Click a chat’s bot count to see its side chats and subagents. You can also right-click the parent and choose **Related chats**. The preview shows up to five chats. Pick a row to open its tab or choose **Show more** to open the expanded list in the right panel. Right-click a child in the panel for all its linked PRs. Native subagent details are available while the parent transcript is loaded.
- To continue work on another device or project, choose it in an open chat’s **Work in** menu. Slate prepares a new draft with the original chat attached. You can edit it before sending.

## Projects and subagents

- Click a project icon to preview a new symbol, initials, emoji or image. Choose a background, adjust its opacity and resize the icon. Select **Save** to apply it. Slate keeps these style adjustments on this device.
- In the panel, click **Needs input**, **Needs approval** or the pending count to open the next request, even with Subagents folded. The options menu appears on hover.
- **Settings → Activity & Notifications → Auto-resolve subagents** controls cleanup. Successful results turn gray in place after two minutes by default. You can adjust the delay, wait until review or turn it off. The panel shows five agents at first, with requests and active work above settled results. **Show more** reveals the rest.

## GitHub references in a chat

Slate keeps pull request links on this device across branch changes and merges. The sidebar shows the current PR. Click **+N** to open the others, or use the chat’s details panel to open or unlink individual PRs. Open and draft PRs take priority over completed work.

- When the agent runs `gh pr create`, Slate checks the returned GitHub URL and links the verified PR to the chat that ran the command. This works across worktrees. The template reads completed commands in the active chat and its open side chats, and checks recent replies when you return.
- In a GitHub project, type `#43` in the composer or a side chat. GitHub (Slate) checks the number using your local GitHub CLI sign-in and shows the issue or PR with its title and state. Tab or Enter selects the suggestion. Escape keeps the text as typed. Sending shares the selected URLs with the agent. Only PRs enter the chat’s linked PR list. The built-in GitHub plugin supports PR suggestions only.
- Right-click a PR link in the transcript to link or unlink it. You can also right-click the chat and choose **Link pull request…** to enter a number or URL directly.
- Unlinking removes just that association. The same branch or replayed command cannot add it back. You can link it again explicitly.

The GitHub integration supplies branch matches and PR status. A missing result or failed lookup leaves existing links intact. Linking never changes your checkout or closes a PR.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Built on Zeron's interface code (MIT). See `LICENSE`.
- Black Sand uses [Balazs Busznyak’s photograph of Reynisfjara](https://unsplash.com/photos/aerial-view-of-beach-shore-T5MCCh70zYE) under the [Unsplash License](https://unsplash.com/license).
- Himalaya uses a wallpaper from "Mount Everest as seen from Drukair2 PLW edit.jpg" by shrimpo1967 (edit by PLW), CC BY-SA 2.0, via Wikimedia Commons. See `assets/slate/CREDITS.txt`.

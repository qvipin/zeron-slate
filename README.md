# Slate

![Slate in Zeron](preview.png)

Slate gives [Zeron](https://zeron.app) a dark palette, a compact sidebar and two photographic wallpapers.

New chats open on **Black Sand** by default. In **Settings → Appearance → New chat → Wallpaper**, choose **Himalaya** for the original mountain view, **Image** for your own photo or **None** for a plain background.

## Install

Pretty Simple:
1. In Zeron, open **Settings → Templates → Install**.
2. Paste this repository's link, or pick `slate.zeron-template` from the [latest release](../../releases/latest).
3. Allow it in the window Zeron opens, then click **Keep**. Until then it runs as a preview.

Slate's colours apply unless you've picked a theme of your own. To switch to them, choose **Slate** in Settings → Themes.

Zeron checks the link for new versions and asks before updating.

## Sidebar and chat groups

- Press **⌥⌘G** on macOS or **Ctrl+Alt+G** elsewhere to create a group. The **+** beside a group starts a chat there after you choose a project. In a new draft, **Work in → Add to group** lets you choose a folder before sending.
- Choose **Custom order** in the sidebar view menu to arrange pinned groups and pinned chats together. The mixed order stays on this device. Switching to **Recent activity** keeps your earlier pin order.
- Click a chat’s bot count to see its side chats and subagents. You can also right-click the parent and choose **Related chats**. Pick a row to open its panel tab. Native subagent details are available while the parent transcript is loaded.
- To continue work on another device or project, choose it in an open chat’s **Work in** menu. Slate prepares a new draft with the original chat attached. You can edit it before sending.

## Pull requests in a chat

Slate keeps pull request links on this device across branch changes and merges. The sidebar shows the current PR. Click **+N** to open the others, or use the chat’s details panel to open or unlink individual PRs. Open and draft PRs take priority over completed work.

- When the agent runs `gh pr create`, Slate checks the returned GitHub URL and links the verified PR to the chat that ran the command. This works across worktrees. The template reads completed commands in the active chat and its open side chats, and checks recent replies when you return.
- Type `#43` in a GitHub project and choose the verified suggestion. Sending the message links all selected PRs and shares their URLs with the agent. Press Escape to keep plain text.
- Right-click a PR link in the transcript to link or unlink it. You can also right-click the chat and choose **Link pull request…** to enter a number or URL directly.
- Unlinking removes just that association. The same branch or replayed command cannot add it back. You can link it again explicitly.

The GitHub integration supplies branch matches and PR status. A missing result or failed lookup leaves existing links intact. Linking never changes your checkout or closes a PR.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Built on Zeron's interface code (MIT). See `LICENSE`.
- Black Sand uses [Balazs Busznyak’s photograph of Reynisfjara](https://unsplash.com/photos/aerial-view-of-beach-shore-T5MCCh70zYE) under the [Unsplash License](https://unsplash.com/license).
- Himalaya uses a wallpaper from "Mount Everest as seen from Drukair2 PLW edit.jpg" by shrimpo1967 (edit by PLW), CC BY-SA 2.0, via Wikimedia Commons. See `assets/slate/CREDITS.txt`.

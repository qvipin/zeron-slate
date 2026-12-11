# Slate

![Slate in Zeron](preview.png)

A calm, dark, and opinionated template for [Zeron](https://zeron.app): a slate color palette, cleaner sidebar, and the Himalayas at night. 

## Install

Pretty Simple:
1. In Zeron, open **Settings → Templates → Install**.
2. Paste this repository's link, or pick `slate.zeron-template` from the [latest release](../../releases/latest).
3. Allow it in the window Zeron opens, then click **Keep**. Until then it runs as a preview.

Slate's colours apply unless you've picked a theme of your own. To switch to them, choose **Slate** in Settings → Themes.

Zeron checks the link for new versions and asks before updating.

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
- Wallpaper from "Mount Everest as seen from Drukair2 PLW edit.jpg" by shrimpo1967 (edit by PLW), CC BY-SA 2.0, via Wikimedia Commons. See `assets/slate/CREDITS.txt`.

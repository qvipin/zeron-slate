# Contributing to Slate

## Layout

Slate is a Zeron template. Each file here replaces the file at the same path in Zeron's interface; everything else comes from Zeron itself.

| Path | What it is |
| --- | --- |
| `zeron-template.json` | The template's manifest: id, name, version, description. |
| `theme.luau`, `ds/themes/` | The palette, dark and light. |
| `ds/sidebar.luau`, `ds/session_row.luau` | The sidebar: its grid, headings, rows, usage strip and bottom bar. |
| `ds/context_usage.luau`, `ds/composer.luau`, `ds/model_picker.luau`, `ds/provider_card.luau` | Shared usage display preference, percentages, meters and context counts. |
| `screens/chat/shared.luau`, `screens/settings/general.luau` | Model account details and the Usage display control in General. |
| `ds/composer_ask.luau`, `screens/chat/asks.luau` | Direct permission controls, command details and question handling. |
| `ds/account_row.luau`, `ds/settings.luau` | The bottom bar in the settings pane. |
| `ds/surface.luau`, `ds/dropdown.luau` | Highlights and the composer's chips. |
| `ds/badge.luau` | A pull request's mark, one look everywhere (the sidebar, the panel, the GitHub plugin's board, branch and History): Synara's chip, its state's glyph and `#N` in its state's colour, no wash. |
| `ds/context_menu.luau` | Context menus: a glyph's column only in a menu that has glyphs. |
| `ds/activity.luau` | A reply's tool rows: a command without its shell wrapper, whole in a tooltip and opened when cut off; Zeron's own calls as "Used Zeron"; a glyph on every row. |
| `ds/effects.luau` | The new-chat wallpaper's layer effects. |
| `ds/tokens.luau` | The sidebar's Activity card and shelf tokens. |
| `screens/shell/plugin_links.luau`, `screens/chat/pr_activity.luau`, `screens/chat/link_menu.luau` | Per-chat GitHub references, command detection and transcript link actions. |
| `screens/chat/composer.luau` | The new-chat composer and the Zeron mark over it. |
| `screens/chat/lane_tab.luau` | A side chat's project tile in its panel tab. |
| `screens/shell/related_chats.luau` | Live sidebar menu for side chats and subagents, including panel routing. |
| `screens/shell/page.luau` | The default wallpaper. |
| `screens/shell/init.luau` | The new-chat panel's toggle, shortcuts and title-bar placement. |
| `screens/shell/keys.luau` | Slate’s project picker (⇧⌘O), New group (⌥⌘G), optional composer group picker, and temporary Focus composer shortcut (⌘L). |
| `screens/settings/prefs.luau` | Settings' stored choices; Slate's file viewer shows every file by default. |
| `screens/files/init.luau` | Zeron's own, its tree's eye wired to Show hidden and ignored files (until Zeron ships it). |
| `screens/shell/view.luau` | The new-chat page's own panel state. |
| `screens/panel/home.luau` | The panel's empty page with no session: T3 Code's launcher. |
| `screens/panel/init.luau` | The panel's tab strip, side-chat tiles and transcript placement. |
| `screens/panel/browser.luau` | Zeron's own, carried for ⌘L (Focus composer): see below. |
| `assets/slate/` | The wallpaper and its credits. |
| `preview.png` | The screenshot: the README's, and the template's on Zeron's Templates page. |
| `scripts/`, `.githooks/`, `.github/` | Checks. Not part of the template. |

## Carried until Zeron ships it

Slate carries ⌘L (Focus composer, as Paseo's) until Zeron's focus-composer pull request ([zeronsh/zeron#1734](https://github.com/zeronsh/zeron/pull/1734)) is in a Zeron release. Every region it adds is marked with a comment starting `Slate (until Zeron's focus-composer PR ships; then remove):`. Once the release Slate moves to has it:

- Keep `screens/shell/keys.luau` for the project and group shortcuts. Update its Focus composer and browser address entries to match Zeron.
- Remove `screens/panel/browser.luau` and its entries in `.base.json` and the table above if it has no other Slate changes.
- Remove the marked regions in the files Slate already replaces:
  - `screens/shell/init.luau`: `runs["shell.focus_composer"]`.
  - `screens/panel/init.luau`: `focus_composer` in the `LaneModule` type, `focus_address` and `page_has_keyboard` in the `BrowserModule` type, and `M.focus_composer`.
  - `screens/chat/lane_tab.luau`: `focusers`, `composing` and `M.focus_composer`, where `composer()` sets `composing[focus]`, and where `M.Tab` sets `focusers[slot]`.
  - `screens/chat/composer.luau`: `draft_focused` and the wrapped dictation focus and blur, `on_escape` back to `store.escape`, `composer_box`, `composer_w` and `focus_hint`, the `ref` and `on_resize` on `#chat-composer`, and the hint's `ui.show` after `composer()`. Keep the `keys` require for the group shortcut in the Work in menu.
- Then check that Zeron's own versions of these do what the regions did (its own ⌘L, its own hint), and run the checks.

## Working on it

Clone the repository into `~/.zeron/templates/slate`. Zeron reloads a template's files as you save them.

Zeron's MCP tool `template_status` reports any file that fails to load. `export_template` writes a signed `.zeron-template` package for a release.

## Checks

Turn the Git hooks on once per clone:

```sh
git config core.hooksPath .githooks
```

| Check | Run it | What it does |
| --- | --- | --- |
| Attribution | `python3 scripts/lint_attribution.py` | Fails on an AI agent's co-author trailer or a "generated with" footer naming one (people's and plain bots' trailers are fine). It looks in tracked files and in every commit message. The `commit-msg` hook runs it on each new message. |
| Template | `python3 scripts/check_template.py` | Checks that the manifest is valid JSON and has its fields. Checks that both themes parse and that every `assets/...` path the code names exists. Checks that the license and credits are present and that every `.luau` file has balanced brackets and closed strings. |
| Luau | CI only | Compiles every `.luau` file with `luau-compile` (Luau 0.747), which catches syntax errors. Type-checking isn't possible outside Zeron, since `ui` and the rest come from the app. |

To test the new-chat group picker, copy `scripts/slate_new_group_fixture.luau` to the test UI root and `scripts/slate_new_group.test.luau` to its `tests/` directory. Run `zgx test <ui-directory> "New chat in group"` to check folder placement, keyboard selection, and shortcut rebinding.

To test the sidebar popover, copy `scripts/slate_related_fixture.luau` into the test UI root and `scripts/slate_related.test.luau` into its `tests/` directory. Run `zgx test <ui-directory> "Related chats"`.

To test Usage display, copy `scripts/slate_usage.test.luau` into the `tests/` directory of a temporary copy of Zeron's UI with Slate applied. Run `zgx test <ui-directory> "Slate usage"` to exercise both modes in settings, the sidebar, provider cards, the model picker and both composers.

To check permission prompts, copy `scripts/slate_permission_fixture.luau` to the root of the temporary UI and `scripts/slate_approval.test.luau` into its `tests/` directory. Run `zgx test <ui-directory> "Slate permissions"`. The fixture captures responses locally.

To test Issues, copy `.distribution/github-slate` into the test UI as `github_slate`. Copy `scripts/slate_issues_fixture.luau` to the UI root and `scripts/slate_issues.test.luau` into `tests/`. Include the pull request fixtures below for link and draft tests. Run `zgx test <ui-directory> "Slate issues"`. The tests use simulated GitHub responses.

To test pull request links, copy the four `scripts/slate_pr_*.luau` fixture files without `.test.` in their names to the root of the temporary UI. Copy `scripts/slate_pr.test.luau` and `scripts/slate_pr_progress.test.luau` into its `tests/` directory. Run `zgx test <ui-directory> "GitHub refs"`, `zgx test <ui-directory> "PR refs"` and `zgx test <ui-directory> "Thread PRs"`. The fixtures simulate GitHub replies, including delayed and missing results.

CI (`.github/workflows/ci.yml`) runs all three on every push and pull request.

## Zeron releases

`.github/workflows/zeron-release.yml` brings each new Zeron release into Slate (it looks every three hours, or run it by hand from Actions). It fetches Zeron's interface source at the version Slate names in `zeron_version` and at the new one, merges Zeron's changes into each file Slate replaces (a three-way merge: Zeron then, Slate's copy, Zeron now), and runs `scripts/check_zeron_release.py` on the result, which reports:

- files whose merge conflicts with Slate's own changes (left as they were), with Zeron's diffs;
- modules, locale keys and icons Slate uses that no longer exist, module names a file reads but never declares, and module members Zeron may have dropped;
- files that no longer compile.

The report also shows changes in Zeron's main interface for files Slate follows v2 for. These diffs are informational and may contain features worth porting by hand.

When every check passes and the only changes are to `zeron_version` or `.base.json`, the fingerprints Zeron's own "out of date" check uses, it commits them straight to `main`. If `.base.json` moves, the commit body lists up to 50 paths from the report's main-only section, one per line. When Zeron's changes are merged into Slate's files and every check passes, it opens a pull request with the merged files and updated release metadata. Otherwise it opens an issue with the report. Changes to Slate's interface files reach `main` when you merge the pull request.

## Attribution

Slate is credited to its people, never an AI agent. Co-author trailers for people and plain bots (github-actions, dependabot) are fine. Commits and files must not carry an AI agent's co-author trailer (Claude, Codex, Copilot, Cursor, Gemini and the like), a "generated with" footer naming one, or an AI company's noreply address. The attribution check enforces this.

## Releasing

1. Bump `version` in `zeron-template.json`.
2. Run `export_template` for `slate`.
3. Attach `~/.zeron/template-exports/slate.zeron-template` to the GitHub release.

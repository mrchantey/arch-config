# claude

Claude Code's settings and the Claude Desktop app's look, shared by every machine. Stow skips this README, as it does any `README.*` at a package's top level.

## Where each setting lives

| Setting | Home | Synced by |
| --- | --- | --- |
| Claude Code: model, effort, permissions, plugins, output style | `.claude/settings.json`, read by the CLI and by Desktop's Code tab | stow |
| How a factory runner's session stands, shown live on every machine | `hooks` in `.claude/settings.json`, which run the factory's `.agents/scripts/live-state.py`: its header says what is sent, and a session driving no runner sends nothing | stow |
| The desktop look | `.claude/mods/omarchy-look`, loaded by `CLAUDE_CODE_PLUGIN_DIRS` in `settings.json` | stow |
| Launch flags | `stow/electron/.config/claude-desktop-flags.conf` (`docs/chromium-flags.md`) | stow |
| Desktop's own preferences: notifications, keep awake, shortcuts, worktree limits | `files/claude-desktop/preferences.json` | `just sync-claude-desktop` |
| Connectors, branch prefix, archiving on a merged PR | the Claude account | Anthropic |
| Desktop's security settings, trusted folders and local MCP servers | `~/.config/Claude/claude_desktop_config.json` | nothing, set on each machine |

Never stow anything from `~/.config/Claude`: `config.json` holds the sign-in tokens, and the app rewrites its files as it runs.

## The look

`omarchy-look` is a mod, a Claude Code plugin whose hooks module calls `$.theme.set` as each session starts. It gives the app Zed's Gruvbox Light Soft in light mode and Omarchy's Everforest in dark mode. The app follows the system's mode while its Appearance setting is System, so `scripts/theme-toggle.sh` changes both.

The colors are in `hooks/register.ts`. A theme belongs to a session, so an edit shows in the next session opened. After a Claude update leaves some colors behind, ask Claude to copy `make-colors.js` and `make-colors.d.ts` again from its `plugin-authoring` skill.

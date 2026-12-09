# agents

Global instructions and user skills for every agent runtime on the machine. Stow skips this README, as it does any `README.*` at a package's top level.

## One set of instructions

Every agent reads `.agents/AGENTS.md`, stowed to `~/.agents/AGENTS.md`, which is where Zed reads it. Claude Code and Codex each insist on their own path, so this package also stows `.claude/CLAUDE.md` and `.codex/AGENTS.md` as links back to it. Edit the one file; never give a tool its own copy.

## Codex settings

This package also stows `~/.codex/config.toml` and `~/.codex/rules/default.rules`. `just stow-symlinks` does not replace existing regular files, so move them aside once before adopting the shared settings. Both `~/.codex` and `~/.codex/rules` stay real directories, so login credentials, sessions, and other rules stay local. Codex can write through the config symlink, so a settings change made in Codex can show up in git. Keep secrets out of the shared settings.

## Skills

User skills live in `.agents/skills`, which `just stow-symlinks` links to `~/.agents/skills` by hand, since Omarchy pre-creates that path as a real dir and stow cannot fold it. Zed's own agent and Codex read `~/.agents/skills`; Claude Code reads only `~/.claude/skills`, so this package also stows `.claude/skills -> ../.agents/skills`. That covers both the `claude` CLI and Zed's Claude agent, whose ACP adapter bundles its own Claude Code. Omarchy pre-creates `~/.claude/skills` as a real dir too, so the recipe clears it first: stow cannot replace a real dir with a link, and one conflict aborts every package.

`stow-symlinks` links Omarchy's bundled skills from `$OMARCHY_PATH/default/agents/skills/` into the shared directory and git ignores those links. Omarchy 4.6's own skill linker rejects directory symlinks, but its migrations only run once. We keep the shared layout rather than changing it in anticipation of another migration. Claude Code writes its claude.ai sync data to `~/.claude/skills/synced/`, which is also shared and gitignored.

Project skills follow the same pattern: they live in a repo's `.agents/skills`, with a `.claude/skills -> ../.agents/skills` link beside it.

# agents

User skills and agent settings for every agent runtime on the machine. Stow skips this README, as it does any `README.*` at a package's top level.

## Two owners

The global instructions and the skills that run plans (`plan-author`, `plan-execute`, `runner-provision`) are the factory repo's, `~/me/factory/.agents/`, private and cloned by `just pull-repos`. Its own `just install`, run here as `just install-factory`, links them into place, and this repo names none of its files. This package holds every other user skill. A skill about one project is that project's own, in its `.agents/skills`: beet's are read there by every repository building on it.

## One set of instructions

The global instructions are the factory's `.agents/AGENTS.md`, which its install links to `~/.agents/AGENTS.md` for Zed, and to `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` for Claude Code and Codex. Claude Code's native `AGENTS.md` support is for project instructions, not a replacement for that global link.

[Claude Code v2.1.277 or later reads project `AGENTS.md` directly](https://code.claude.com/docs/en/memory#agents-md), so this repo has no root `CLAUDE.md` shim. The stowed [Claude Code settings](../claude/.claude/settings.json) select `claude-md-and-agents-md` so a `CLAUDE.local.md` or ancestor `CLAUDE.md` does not suppress `AGENTS.md`.

## Codex settings

This package also stows `~/.codex/rules/default.rules`. `just stow-symlinks` does not replace an existing regular file, so move it aside once before adopting the shared rules. Both `~/.codex` and `~/.codex/rules` stay real directories, so login credentials, sessions, and other rules stay local.

`~/.codex/config.toml` is each machine's own, never stowed: the CLI and the ChatGPT desktop app share it, and the app writes its plugins, MCP servers, local paths and version into it. `just sync-codex` carries the shared settings between it and `files/codex/config.toml`, in whichever direction each changed; the header of `scripts/codex-settings.py` says which. Keep secrets out of the shared settings.

## Skills

`~/.agents/skills` is a real directory of links, one per skill, from each owner of skills: this package's `.agents/skills` (stowed link by link), Omarchy's bundled skills from `$OMARCHY_PATH/default/agents/skills/` (linked by `just stow-symlinks`), and the factory's. Zed's own agent and Codex read `~/.agents/skills`; Claude Code reads only `~/.claude/skills`, which `just stow-symlinks` links to it. That covers both the `claude` CLI and Zed's Claude agent, whose ACP adapter bundles its own Claude Code. Omarchy pre-creates `~/.claude/skills` as a real dir, so the recipe clears it first.

A skill created straight in `~/.agents/skills` lands in no repository: create it in this package or in the factory and rerun the recipe that links it. Claude Code writes its claude.ai sync data to `~/.claude/skills/synced/`, which sits in that directory and in no repository.

Project skills follow the same pattern: they live in a repo's `.agents/skills`, with a `.claude/skills -> ../.agents/skills` link beside it.

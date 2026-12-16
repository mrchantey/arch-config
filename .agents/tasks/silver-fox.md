## 2026-12-16 the agents repo is now factory, and holds the plan skills (from rainbow-cat)

`~/me/agents` (github `mrchantey/agents`) is renamed `~/me/factory` (`mrchantey/factory`). The phased-plan skills and the global instructions moved into it and it links them into place itself, see `stow/agents/README.md`. Until these steps run, this machine has no phased-plan skills and no global instructions, so run them before anything else. No link is left at the old path, so an agent session started before these steps loses its paths.

- [ ] (ask first) confirm no other agent session is running on this machine
- [ ] `[[ -e ~/me/factory ]] || { git -C ~/me/agents pull --no-rebase --no-edit && mv ~/me/agents ~/me/factory; }`, pulls the factory's own skills and moves the checkout
- [ ] `git -C ~/me/factory remote set-url origin https://github.com/mrchantey/factory.git`, names the renamed upstream
- [ ] `for link in ~/me/*/.agents/*; do target=$(readlink "$link") || continue; [[ $target == "$HOME"/me/agents/* ]] && ln -sfn "$HOME/me/factory/${target#"$HOME"/me/agents/}" "$link"; done; true`, points each integration checkout's `.agents` links at the new path
- [ ] `just stow-symlinks`, makes `~/.agents/skills` a real directory of links and points `~/.claude/skills` at it
- [ ] `just install-factory`, links the factory's skills and the global instructions, expect `install: 3 skills and the standing instructions linked`
- [ ] `cd ~/me/beet && ~/.agents/skills/worktree-provision/provision.sh "$(git worktree list | grep -c '/worktrees/beet/wt')"`, relinks each worktree and swaps a worktree's own `assets` folder for a link to the integration checkout's where it holds nothing more, expect exit 0 and no `provision:` line on a second run
- [ ] `~/.agents/skills/phased-plan-execute/factory-sync.sh -m "silver-fox: renamed to factory"`, sweeps what was left unsynced, expect `factory-sync: factory at <sha>`

Verify: `readlink ~/.claude/CLAUDE.md ~/.agents/skills/phased-plan-execute` both print paths under `~/me/factory/.agents`, `ls ~/me/agents` fails, `find ~/me -maxdepth 3 -type l -lname '*me/agents*'` prints nothing, and a new Claude Code session lists `phased-plan-execute`.

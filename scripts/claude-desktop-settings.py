#!/usr/bin/env python3
"""Sync Claude Desktop's portable preferences with files/claude-desktop/preferences.json.

The app keeps its preferences in ~/.config/Claude/claude_desktop_config.json among account
ids, open sessions and the device's name, and rewrites the whole file as it runs, so the
file cannot be stowed. This carries only the keys in PORTABLE, in whichever direction each
one changed since the last sync: a change made in the app is captured into the repo, one
pulled from another machine is applied to the app. Changed on both sides, this machine's wins.

The app writes its copy in memory over ours, so nothing is applied while it runs: the change
stays pending and the next sync with the app closed applies it.

Never carried: permissions, trusted folders and every other security setting, which are
chosen on each machine; `mcpServers`, which can hold keys; and what the account syncs itself
(branch prefix, archiving on a merged PR).

Usage: just sync-claude-desktop
"""

import json
import os
import tempfile
from pathlib import Path

PORTABLE = (
    "ccAutoArchiveInactiveDays",
    "ccKeepAwakeOnBattery",
    "ccKeepAwakeWhileWorking",
    "ccMaxWarmWorktrees",
    "ccNewTaskPrompt",
    "ccNextActions",
    "ccPromptSuggestions",
    "ccWorktreeReapAfterHours",
    "dictationShortcut",
    "dockBounceEnabled",
    "keepAwakeEnabled",
    "legacyQuickEntryEnabled",
    "menuBarEnabled",
    "notificationLevels",
    "notificationSound",
    "pauseDownloadsOnLowData",
    "quickEntryDictationShortcut",
    "quickEntryShortcut",
)


def merge(app: dict, repo: dict, base: dict | None) -> tuple[dict, dict]:
    """The preferences to capture into the repo and to apply to the app.

    A value of None is a key at the app's default, ie absent from the file. `base` is what
    both sides held at the last sync, None on a machine's first, where the repo wins.
    """
    capture, apply = {}, {}
    for key in PORTABLE:
        ours, theirs = app.get(key), repo.get(key)
        if ours == theirs:
            continue
        ours_changed = theirs is None if base is None else ours != base.get(key)
        (capture if ours_changed else apply)[key] = ours if ours_changed else theirs
    return capture, apply


def patch(preferences: dict, changes: dict) -> dict:
    """`preferences` with `changes` applied, None removing a key."""
    return {key: value for key, value in {**preferences, **changes}.items() if value is not None}


def read(path: Path) -> dict | None:
    return json.loads(path.read_text()) if path.exists() else None


def write(path: Path, value: dict) -> None:
    """Replaces the file atomically, private to this user unless it already has a mode."""
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = path.stat().st_mode & 0o777 if path.exists() else 0o600
    handle, temporary = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    with os.fdopen(handle, "w") as file:
        file.write(json.dumps(value, indent=2) + "\n")
    os.chmod(temporary, mode)
    os.replace(temporary, path)


def is_running(config_dir: Path) -> bool:
    """Whether the app holds this directory, by Chromium's `SingletonLock -> <host>-<pid>`."""
    try:
        pid = int(os.readlink(config_dir / "SingletonLock").rpartition("-")[2])
        os.kill(pid, 0)
    except (OSError, ValueError):
        return False
    return True


def sync(config_dir: Path, repo_file: Path, base_file: Path) -> list[str]:
    """Runs one sync, returning a line for each preference it moved or left pending."""
    config_file = config_dir / "claude_desktop_config.json"
    config = read(config_file) or {}
    app = config.get("preferences", {})
    repo = read(repo_file) or {}
    base = read(base_file)
    capture, apply = merge(app, repo, base)

    if capture:
        repo = dict(sorted(patch(repo, capture).items()))
        write(repo_file, repo)
    pending = apply if apply and is_running(config_dir) else {}
    if apply and not pending:
        config["preferences"] = patch(app, apply)
        write(config_file, config)

    # a pending key keeps its old base, so the next sync still sees it as the repo's change
    settled = {key: value for key, value in repo.items() if key in PORTABLE}
    previous = {key: app.get(key) for key in pending}
    write(base_file, patch(settled, previous))

    applied = {} if pending else apply
    return (
        [f"captured {key}" for key in capture]
        + [f"applied {key}" for key in applied]
        + [f"PENDING {key}, quit Claude Desktop and run this again" for key in pending]
    )


if __name__ == "__main__":
    home = Path.home()
    lines = sync(
        config_dir=home / ".config/Claude",
        repo_file=Path(__file__).resolve().parent.parent / "files/claude-desktop/preferences.json",
        base_file=home / ".local/state/arch-config/claude-desktop-preferences.json",
    )
    print("\n".join(lines or ["nothing to sync"]))

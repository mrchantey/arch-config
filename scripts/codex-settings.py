#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["tomlkit"]
# ///
"""Sync Codex's shared settings between ~/.codex/config.toml and files/codex/config.toml.

The CLI and the ChatGPT desktop app share ~/.codex/config.toml, and the app writes plugins,
MCP servers, local paths and its own version into it, so the file cannot be stowed. This
carries only the keys in SHARED, in whichever direction each one changed since the last
sync: a change made in Codex is captured into the repo, one pulled from another machine is
applied to Codex. Changed on both sides, this machine's wins.

Codex edits the file as it is on disk, so this is safe while it runs. A running session
takes an applied setting from its next start.

Usage: just sync-codex
"""

from pathlib import Path

import tomlkit

import settings_sync

# key paths, `*` matching every key of its table
SHARED = (
    ("model",),
    ("model_reasoning_effort",),
    ("projects", "*", "trust_level"),
    ("realtime", "voice"),
)


def shared(document: dict, pattern: tuple, path: tuple = ()):
    """Each (key path, value) in `document` that `pattern` matches."""
    head, *rest = pattern
    for name in list(document) if head == "*" else [head]:
        if name not in document:
            continue
        value = document[name]
        if not rest:
            yield (*path, name), value
        elif isinstance(value, dict):
            yield from shared(value, tuple(rest), (*path, name))


def settings(document: dict) -> dict:
    return {path: value for pattern in SHARED for path, value in shared(document, pattern)}


def patch(document: dict, changes: dict) -> None:
    """Applies `changes` to `document` in place, None removing a key and any table it empties."""
    for path, value in changes.items():
        *parents, name = path
        tables = [document]
        for depth, parent in enumerate(parents):
            if parent not in tables[-1]:
                # only the table holding the key gets a header of its own
                is_super = depth < len(parents) - 1
                tables[-1][parent] = tomlkit.table(is_super_table=is_super)
            tables.append(tables[-1][parent])
        if value is not None:
            tables[-1][name] = value
            continue
        del tables[-1][name]
        for depth in range(len(parents), 0, -1):
            if not tables[depth]:
                del tables[depth - 1][parents[depth - 1]]


def read(path: Path) -> tomlkit.TOMLDocument:
    return tomlkit.parse(path.read_text()) if path.exists() else tomlkit.document()


def sync(config_file: Path, repo_file: Path, base_file: Path) -> list[str]:
    """Runs one sync, returning a line for each setting it moved."""
    config, repo = read(config_file), read(repo_file)
    ours, theirs = settings(config), settings(repo)
    base = settings(read(base_file)) if base_file.exists() else None
    keys = sorted(ours.keys() | theirs.keys() | (base or {}).keys())
    capture, apply = settings_sync.merge(ours, theirs, base, keys)

    for file, document, changes in ((repo_file, repo, capture), (config_file, config, apply)):
        if changes:
            patch(document, changes)
            settings_sync.write(file, tomlkit.dumps(document))
    settings_sync.write(base_file, tomlkit.dumps(repo))

    return [f"captured {'.'.join(key)}" for key in capture] + [
        f"applied {'.'.join(key)}" for key in apply
    ]


if __name__ == "__main__":
    home = Path.home()
    lines = sync(
        config_file=home / ".codex/config.toml",
        repo_file=Path(__file__).resolve().parent.parent / "files/codex/config.toml",
        base_file=home / ".local/state/arch-config/codex-settings.toml",
    )
    print("\n".join(lines or ["nothing to sync"]))

"""Keeping an app's shared settings in the repo, for an app that writes its own settings file.

Such a file holds the app's own state among the settings, so it cannot be stowed. A sync
carries only the settings named as shared, each in whichever direction it changed since the
last sync.
"""

import os
import tempfile
from pathlib import Path


def merge(app: dict, repo: dict, base: dict | None, keys) -> tuple[dict, dict]:
    """The settings to capture into the repo and to apply to the app, of those in `keys`.

    A value of None is a key at the app's default, ie absent from the file. `base` is what
    both sides held at the last sync, None on a machine's first, where the repo wins. A key
    changed on both sides goes this machine's way.
    """
    capture, apply = {}, {}
    for key in keys:
        ours, theirs = app.get(key), repo.get(key)
        if ours == theirs:
            continue
        ours_changed = theirs is None if base is None else ours != base.get(key)
        (capture if ours_changed else apply)[key] = ours if ours_changed else theirs
    return capture, apply


def write(path: Path, text: str) -> None:
    """Replaces the file atomically, private to this user unless it already has a mode."""
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = path.stat().st_mode & 0o777 if path.exists() else 0o600
    handle, temporary = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    with os.fdopen(handle, "w") as file:
        file.write(text)
    os.chmod(temporary, mode)
    os.replace(temporary, path)

#!/usr/bin/env python3
"""sweep.py PROFILE HOURS [--dry-run]: delete one cargo profile's stale build units.

A unit is a `build/<crate>/<hash>` dir. A unit written or read within HOURS is a
root, every unit a root depends on is kept with it, the rest are deleted. Usage
cannot be read off the unit itself: `/home` is mounted `noatime` and cargo writes
nothing when a unit is fresh, so a dependency built days ago and reused on every
build looks as old as a dead one. Its dependents name it though, each fingerprint
JSON listing its deps' fingerprint hashes, and the unit's own
`fingerprint/<kind>-<name>` holds that hash as little-endian hex.

`incremental/<crate>-<hash>` dirs carry no such link, rustc names them by its own
hash, so they go once nothing under them was touched for HOURS; losing one costs
a single non-incremental build of that crate.

The caller holds the profile's cargo locks. Anything unreadable is kept. An older
cargo's `build/<crate>-<hash>` holds no fingerprint, so it is.
"""

import json
import os
import shutil
import sys
import time


def main():
    profile, hours = sys.argv[1], float(sys.argv[2])
    dry_run = "--dry-run" in sys.argv[3:]
    cutoff = time.time() - hours * 3600

    units = build_units(profile)
    stale = sweep_targets(units, cutoff)
    incremental = stale_incremental(profile, cutoff)

    freed = 0
    for path in [unit.path for unit in stale] + incremental:
        freed += disk_usage(path)
        if not dry_run:
            shutil.rmtree(path, ignore_errors=True)
    if not dry_run:
        remove_empty_crate_dirs(os.path.join(profile, "build"))

    verb = "would free" if dry_run else "freed"
    print(
        f"{verb} {human(freed)}\t{profile}"
        f" ({len(stale)} of {len(units)} units, {len(incremental)} incremental)"
    )


class Unit:
    """One `build/<crate>/<hash>` dir and its fingerprint links."""

    def __init__(self, path):
        self.path = path
        # fingerprint hashes this unit is known by
        self.ids = set()
        # fingerprint hashes of the units it depends on
        self.deps = set()
        # unreadable fingerprint, so never deleted
        self.pinned = False
        self.live = False
        self.read_fingerprints()

    def read_fingerprints(self):
        fingerprint = os.path.join(self.path, "fingerprint")
        try:
            names = os.listdir(fingerprint)
        except OSError:
            self.pinned = True
            return
        for name in names:
            path = os.path.join(fingerprint, name)
            try:
                if name.endswith(".json"):
                    with open_unread(path) as file:
                        self.deps.update(dep[3] for dep in json.load(file)["deps"])
                elif "." not in name and not name.startswith(("dep-", "output-")):
                    with open_unread(path) as file:
                        self.ids.add(int.from_bytes(bytes.fromhex(file.read().strip()), "little"))
            except (OSError, ValueError, KeyError, IndexError, TypeError):
                self.pinned = True
        if not self.ids:
            self.pinned = True


def open_unread(path):
    """opens path leaving its atime alone, so where atime is kept a sweep never counts as a use"""

    def opener(path, flags):
        try:
            return os.open(path, flags | os.O_NOATIME)
        except PermissionError:  # only a file's owner may ask for it
            return os.open(path, flags)

    return open(path, opener=opener)


def build_units(profile):
    build = os.path.join(profile, "build")
    units = []
    for crate in sorted(os.listdir(build)) if os.path.isdir(build) else []:
        crate_dir = os.path.join(build, crate)
        if os.path.isdir(crate_dir):
            units += [Unit(os.path.join(crate_dir, h)) for h in os.listdir(crate_dir)]
    return units


def sweep_targets(units, cutoff):
    """marks the roots and their dependency closure live, returning the rest"""
    by_id = {}
    for unit in units:
        for id in unit.ids:
            by_id[id] = unit
    queue = [unit for unit in units if unit.pinned or touched_since(unit.path, cutoff)]
    for unit in queue:
        unit.live = True
    while queue:
        for id in queue.pop().deps:
            dep = by_id.get(id)
            if dep and not dep.live:
                dep.live = True
                queue.append(dep)
    return [unit for unit in units if not unit.live]


def stale_incremental(profile, cutoff):
    incremental = os.path.join(profile, "incremental")
    if not os.path.isdir(incremental):
        return []
    dirs = [os.path.join(incremental, name) for name in os.listdir(incremental)]
    return [path for path in dirs if os.path.isdir(path) and not touched_since(path, cutoff)]


def touched_since(path, cutoff):
    """whether anything under path was written, or a file read where atime is kept, after cutoff

    A directory's atime is left out: listing it, as this walk does, sets it.
    """
    for root, dirs, files in os.walk(path):
        for name in dirs + files:
            try:
                stat = os.lstat(os.path.join(root, name))
            except OSError:
                continue
            read = stat.st_atime if name in files else 0
            if max(stat.st_mtime, read) > cutoff:
                return True
    return False


def disk_usage(path):
    total = 0
    for root, _, files in os.walk(path):
        for name in files:
            try:
                total += os.lstat(os.path.join(root, name)).st_blocks * 512
            except OSError:
                pass
    return total


def remove_empty_crate_dirs(build):
    if not os.path.isdir(build):
        return
    for crate in os.listdir(build):
        try:
            os.rmdir(os.path.join(build, crate))
        except OSError:
            pass


def human(size):
    for unit in ["B", "K", "M", "G"]:
        if size < 1024:
            return f"{size:.1f}{unit}"
        size /= 1024
    return f"{size:.1f}T"


if __name__ == "__main__":
    main()

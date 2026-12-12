#!/usr/bin/env python3
"""Lists the cargo workspace packages a change reaches, one per line, to scope a test run.

    affected.py              packages this worktree's change reaches, <branch>..HEAD
    affected.py --since OLD  after rebasing over the branch's move from OLD: packages
                             reached both by the incoming change (OLD..<branch>) and by
                             this worktree's (<branch>..HEAD), where the two can meet

<branch> is the integration checkout's branch. A package is reached when a file under
it changed or it depends on a reached package by path, dev and build dependencies
included. A change to the workspace manifest, lockfile or toolchain reaches every
package. Nothing printed means nothing to test.
"""

import json
import os
import subprocess
import sys

WORKSPACE_WIDE = ("Cargo.toml", "Cargo.lock", "rust-toolchain", "rust-toolchain.toml")
IGNORED = (".agents/",)


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def integration_branch():
    first = next(line for line in git("worktree", "list", "--porcelain").splitlines() if line.startswith("worktree "))
    return git("-C", first.removeprefix("worktree "), "symbolic-ref", "--short", "HEAD").strip()


def workspace():
    """Each package's directory relative to the workspace root, and who depends on whom."""
    meta = json.loads(
        subprocess.run(
            ["cargo", "metadata", "--format-version", "1", "--no-deps"], check=True, capture_output=True, text=True
        ).stdout
    )
    root = meta["workspace_root"]
    # "" for a root package, which owns every file no other package does
    dirs = {pkg["name"]: os.path.relpath(os.path.dirname(pkg["manifest_path"]), root) + "/" for pkg in meta["packages"]}
    dirs = {name: "" if dir == "./" else dir for name, dir in dirs.items()}
    by_dir = {os.path.normpath(os.path.join(root, dir)): name for name, dir in dirs.items()}
    dependents = {name: set() for name in dirs}
    for pkg in meta["packages"]:
        for dep in pkg["dependencies"]:
            name = by_dir.get(os.path.normpath(dep["path"])) if "path" in dep else None
            if name is not None:
                dependents[name].add(pkg["name"])
    return dirs, dependents


def reached(range_spec, dirs, dependents):
    files = [file for file in git("diff", "--name-only", range_spec).splitlines() if not file.startswith(IGNORED)]
    if any(file in WORKSPACE_WIDE or file.startswith(".cargo/") for file in files):
        return set(dirs)
    seeds = set()
    for file in files:
        owners = [name for name, dir in dirs.items() if file.startswith(dir)]
        if not owners:
            return set(dirs)
        seeds.add(max(owners, key=lambda name: len(dirs[name])))
    found, queue = set(seeds), list(seeds)
    while queue:
        for dependent in dependents[queue.pop()] - found:
            found.add(dependent)
            queue.append(dependent)
    return found


def main(args):
    branch = integration_branch()
    dirs, dependents = workspace()
    own = reached(f"{branch}..HEAD", dirs, dependents)
    if not args:
        result = own
    elif len(args) == 2 and args[0] == "--since":
        result = own & reached(f"{args[1]}..{branch}", dirs, dependents)
    else:
        sys.exit(__doc__)
    print("\n".join(sorted(result)))


if __name__ == "__main__":
    main(sys.argv[1:])

# pete.workspaces

Our clone of Omarchy's bar workspace widget, stowed into `~/.config/omarchy/plugins/` by the `omarchy` package. The stock widget only knows ids 1-10, so it lost its focused marker whenever focus sat on another monitor. This one treats each number as a group of synced workspaces (see the header of `stow/hypr/.config/hypr/workspaces.lua`) and switches through `hyprctl eval 'require("hypr.workspaces").show(N)'`, which keeps focus on the monitor you are on.

## Labels

Buttons keep their shortcut number and show the most recently focused Zed project's name across the group, updating on title changes and window moves without polling; other apps do not displace a Zed label. Without Zed, the most recently focused app supplies its desktop-entry name (Chrome is shortened to `Chrome`), with a cleaned-up window class as the fallback; empty groups keep just their number. Within a button, faded dots stand in for spaces, ie `3·r2·beet`, so spaces only part the buttons. The active group is colored and underlined, long names are shortened with the full name in a tooltip, and vertical bars show numbers with project tooltips.

A Zed project inside a runner (see the header of `scripts/runners.sh`) is prefixed by the runner's name, ie `2 r1 beet`. Zed's title carries only the root's basename, so `window_title_format` in `stow/zed/.config/zed/settings.json` appends the active file's absolute path, and the runner is read from that. Without an active file, or with one outside the runner (a dependency's source, say), the label drops back to the bare project name. Zed's session database is no substitute: a window switching between projects keeps a row per path, and nothing maps its window IDs to Hyprland's.

## Files

- `Workspaces.qml`: the widget
- `Labels.js`: label logic, kept free of Quickshell so it can be tested
- `tests/tst_labels.qml`: regression tests for `Labels.js`

Run the tests from this directory with Qt 6's runner; the bare `/usr/bin/qmltestrunner` is Qt 5 and rejects the versionless imports:

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests
```

Edits do not always hot-reload, Qt keeps the old component cached; `omarchy restart shell` picks them up.

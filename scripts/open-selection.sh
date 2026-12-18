#!/bin/bash
# Open the highlighted path in Folio or a terminal, and open the file itself too.
#
#   open-selection <files|terminal>
#
# Bound to Super+Alt+F (files) and Super+Alt+T (terminal) in bindings.lua. The
# path comes from Wayland's primary selection, so highlighting it is enough,
# the clipboard is left alone. A relative path resolves against the focused
# window's directory (omarchy-cmd-terminal-cwd, which also knows Folio's), so a
# name highlighted in `ls` output works as is.
#
# For a directory, Folio or the terminal opens in it. For a file:
#   files     Folio reveals it, selected in its folder (FileManager1.ShowItems),
#             and its default app opens it.
#   terminal  The terminal opens in its folder. A program (ELF or #! script
#             with the executable bit) runs there, leaving the shell open after;
#             anything else opens in its default app.
#
# Anything that is not an existing path (nothing highlighted, a stale selection
# from another app) falls back to the focused window's directory, like
# omarchy-launch-files-cwd and omarchy-launch-terminal.
# Dependencies: wl-clipboard, libnotify, folio, omarchy.
set -euo pipefail

mode=${1:-}
if [[ $mode != files && $mode != terminal ]]; then
  echo "usage: open-selection <files|terminal>" >&2
  exit 2
fi

cwd=$(omarchy-cmd-terminal-cwd)
target=$cwd
file=""

# A clipboard owner can stop responding, so bound the read.
selection=$(timeout 2s wl-paste --primary --no-newline --type text 2>/dev/null | head -n1 || true)

# Trims whitespace, quotes, file:// and a trailing :line[:col], expands ~ and
# resolves against the focused window's directory.
resolve() {
  local path=$1
  path=${path#"${path%%[![:space:]]*}"}
  path=${path%"${path##*[![:space:]]}"}
  [[ $path =~ ^\'(.*)\'$ || $path =~ ^\"(.*)\"$ ]] && path=${BASH_REMATCH[1]}
  if [[ $path == file://* ]]; then
    path=${path#file://}
    path=$(printf '%b' "${path//%/\\x}")
  fi
  [[ $path == "~" || $path == "~/"* ]] && path=$HOME${path:1}
  [[ $path == /* ]] || path=$cwd/$path
  local _
  for _ in 1 2 3; do
    [[ ! -e $path && $path =~ ^(.+):[0-9]*$ ]] || break
    path=${BASH_REMATCH[1]}
  done
  [[ -e $path ]] && realpath -- "$path"
}

if [[ -n ${selection//[[:space:]]/} ]]; then
  if resolved=$(resolve "$selection"); then
    if [[ -d $resolved ]]; then
      target=$resolved
    else
      file=$resolved
      target=$(dirname -- "$resolved")
    fi
  else
    notify-send -a "Open selection" -t 4000 "Not a path, opening the current folder" "${selection:0:120}"
  fi
fi

# A program: executable and either ELF or a #! script, so a data file that
# merely carries the executable bit opens in its app instead of running.
is_program() {
  [[ -x $1 ]] || return 1
  local magic
  magic=$(head -c4 -- "$1" | od -An -c | tr -d ' ')
  [[ $magic == 177ELF || $magic == "#!"* ]]
}

open_in_app() {
  setsid uwsm-app -- xdg-open "$1" >/dev/null 2>&1 &
}

case $mode in
  files)
    if [[ -n $file ]]; then
      uri="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$file")"
      {
        gdbus call --session --dest org.freedesktop.FileManager1 \
          --object-path /org/freedesktop/FileManager1 \
          --method org.freedesktop.FileManager1.ShowItems "['$uri']" "" >/dev/null 2>&1 ||
          setsid uwsm-app -- folio "$target" >/dev/null 2>&1
      } &
      open_in_app "$file"
    else
      setsid uwsm-app -- folio "$target" >/dev/null 2>&1 &
    fi
    ;;
  terminal)
    if [[ -n $file ]] && is_program "$file"; then
      shell=${SHELL:-bash}
      exec omarchy-launch-terminal --dir="$target" -- "$shell" -c '"$1"; exec "$0"' "$shell" "$file" >/dev/null 2>&1
    fi
    [[ -n $file ]] && open_in_app "$file"
    exec omarchy-launch-terminal --dir="$target" >/dev/null 2>&1
    ;;
esac

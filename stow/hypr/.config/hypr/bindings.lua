-- mrchantey omarchy keybindings
--
-- SUPER:       common shortcuts
-- SUPER CTRL:  application level shortcuts
-- SUPER ALT:   windowing shortcuts
-- SUPER SHIFT: os shortcuts
--
-- Ported from bindings.conf for Omarchy 4 (quattro). Keys are unchanged; the
-- syntax is now Lua. See current bindings with: omarchy menu keybindings --print
--
-- Every `hl.unbind` below names the Omarchy default it displaces. Unlike the old
-- .conf files, re-binding a key does NOT silently replace the default -- both
-- binds would fire -- so each conflict has to be unbound first.

-- Chrome is launched directly rather than through `omarchy-launch-browser`. That
-- script treats any argument as a URL (the check is just "not --private"), so our
-- --profile-directory flag makes it follow the launch with omarchy-hyprland-focus-app,
-- which focuses the FIRST matching window in `hyprctl clients` -- an already-open
-- Chrome on another workspace -- yanking us over there. We always want the new
-- window here, on the current workspace.
-- Note this is focus stealing, NOT the placement bug that scripts/launch-here.sh
-- handles for clicked links: the launch itself was always correct.
local browser = "uwsm app -- google-chrome-stable --new-window"

-- Not `uwsm app -- $EDITOR`: in the Hyprland session $EDITOR is omarchy's own
-- `omarchy-launch-editor --inline` (our .bashrc's EDITOR=zed only reaches
-- interactive shells), so that expanded to the same script anyway, and it
-- already does its own uwsm-app wrapping. Which editor it opens comes from
-- ~/.local/state/omarchy/defaults/editor, written by `just setup-editor`.
local editor = "omarchy-launch-editor"

local workspaces = require("hypr.workspaces")

--------------------------------------------------------------------------------
-- OS (SUPER SHIFT)
--------------------------------------------------------------------------------
o.bind("SUPER + SHIFT + L", "Lock", "omarchy-system-lock")
o.bind("SUPER + SHIFT + R", "󰜉 Restart", "systemctl reboot")
o.bind("SUPER + SHIFT + S", "󰐥 Shutdown", "systemctl poweroff")
o.bind("SUPER + SHIFT + Z", "󰤄 Suspend", "systemctl suspend")
o.bind("SUPER + SHIFT + H", " Relaunch Hyprland", "uwsm stop")
o.bind("SUPER + SHIFT + O", "󱄄 Omarchy Screensaver", "omarchy-launch-screensaver force")
o.bind("SUPER + SHIFT + W", "Count selected words", "~/me/arch-config/scripts/word-count.sh")

--------------------------------------------------------------------------------
-- WINDOWING (SUPER ALT)
--------------------------------------------------------------------------------
hl.unbind("SUPER + W") -- was: Close window (moved to SUPER + Q, which frees SUPER + W for the work browser)
o.bind("SUPER + Q", "Close active window", hl.dsp.window.close())
hl.unbind("CTRL + ALT + DELETE") -- was: Close all windows (moved to SUPER + SHIFT + Q)
o.bind("SUPER + SHIFT + Q", "Close all windows", "omarchy-hyprland-window-close-all")

o.bind("SUPER + ALT + M", "Adds a master to the master side", hl.dsp.layout("addmaster"))
hl.unbind("SUPER + BACKSPACE") -- was: Toggle window transparency
o.bind("SUPER + BACKSPACE", "Swaps the current window with master", hl.dsp.layout("swapwithmaster"))
o.bind("SUPER + BACKSLASH", "Sets the orientation for the current workspace to center", hl.dsp.layout("orientationcenter"))

-- Master-layout orientation on up/down, push the window to the next monitor on
-- left/right. Each of these displaces "Move window to group on <dir>". The other
-- monitor already shows this workspace number (see workspaces.lua), so the window
-- lands on the same workspace there, and focus follows it.
for _, orientation in ipairs({
  { key = "UP", name = "top" },
  { key = "DOWN", name = "bottom" },
}) do
  hl.unbind("SUPER + ALT + " .. orientation.key) -- was: Move window to group on <direction>
  o.bind(
    "SUPER + ALT + " .. orientation.key,
    "Sets the orientation for the current workspace to " .. orientation.name,
    hl.dsp.layout("orientation" .. orientation.name)
  )
end
for _, direction in ipairs({
  { key = "LEFT", name = "left", selector = "l" },
  { key = "RIGHT", name = "right", selector = "r" },
}) do
  hl.unbind("SUPER + ALT + " .. direction.key) -- was: Move window to group on <direction>
  o.bind(
    "SUPER + ALT + " .. direction.key,
    "Move window to " .. direction.name .. " monitor",
    hl.dsp.window.move({ monitor = direction.selector })
  )
end

--------------------------------------------------------------------------------
-- WORKSPACES (every monitor switches together, see workspaces.lua)
--------------------------------------------------------------------------------
-- Workspace N is a different real workspace on each monitor (N, N + 10, ...), so
-- every Omarchy bind that names a workspace by number or by order is replaced
-- with one that resolves it per monitor. Move-to-workspace lives on SUPER ALT,
-- not the Omarchy default SUPER SHIFT.
for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)

  hl.unbind("SUPER + " .. key) -- was: Switch to workspace N
  hl.unbind("SUPER + SHIFT + " .. key) -- was: Move window to workspace N
  hl.unbind("SUPER + SHIFT + ALT + " .. key) -- was: Move window silently to workspace N
  if workspace <= 5 then
    hl.unbind("SUPER + ALT + " .. key) -- was: Switch to group window N
  end

  o.bind("SUPER + " .. key, "Switch to workspace " .. workspace, function()
    workspaces.show(workspace)
  end)
  o.bind("SUPER + ALT + " .. key, "Move window to workspace " .. workspace, function()
    workspaces.move(workspace)
  end)
  o.bind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. workspace, function()
    workspaces.move(workspace, false)
  end)
end

-- Omarchy's versions step through workspace ids, which would wander onto
-- another monitor's range; these step through workspace numbers.
-- xkbcommon names these Page_Up/Page_Down; the old .conf spelling PAGEUP/PAGEDOWN
-- silently worked but the Lua binder rejects it (same trap as COMMA vs comma).
local function cycle(step)
  return function()
    workspaces.cycle(step)
  end
end
hl.unbind("SUPER + TAB") -- was: Next workspace
hl.unbind("SUPER + SHIFT + TAB") -- was: Previous workspace
hl.unbind("SUPER + mouse_down") -- was: Scroll active workspace forward
hl.unbind("SUPER + mouse_up") -- was: Scroll active workspace backward
o.bind("SUPER + TAB", "Next workspace", cycle(1))
o.bind("SUPER + SHIFT + TAB", "Previous workspace", cycle(-1))
o.bind("SUPER + Page_Up", "Previous workspace", cycle(-1))
o.bind("SUPER + Page_Down", "Next workspace", cycle(1))
o.bind("SUPER + mouse_down", "Scroll active workspace forward", cycle(1))
o.bind("SUPER + mouse_up", "Scroll active workspace backward", cycle(-1))

-- Hyprland's own history would count the other monitors' catch-up switches.
hl.unbind("SUPER + CTRL + TAB") -- was: Former workspace
o.bind("SUPER + CTRL + TAB", "Former workspace", workspaces.previous)

-- Moving a whole workspace to another monitor would put it out of step with
-- the rest, so trade this monitor's windows with that one's instead.
for _, direction in ipairs({
  { key = "LEFT", name = "left", selector = "l" },
  { key = "RIGHT", name = "right", selector = "r" },
  { key = "UP", name = "up", selector = "u" },
  { key = "DOWN", name = "down", selector = "d" },
}) do
  hl.unbind("SUPER + SHIFT + ALT + " .. direction.key) -- was: Move workspace to <direction> monitor
  o.bind("SUPER + SHIFT + ALT + " .. direction.key, "Swap windows with " .. direction.name .. " monitor", function()
    workspaces.swap(direction.selector)
  end)
end

--------------------------------------------------------------------------------
-- APPLICATIONS (SUPER CTRL)
--------------------------------------------------------------------------------
-- SUPER + RETURN is left on the Omarchy default: omarchy-launch-terminal already
-- opens in the active terminal's cwd (it wraps xdg-terminal-exec --dir), which is
-- the only reason we used to override it. Which terminal it picks is declared in
-- xdg-terminals.list (stowed by the ghostty package), NOT $TERMINAL -- without
-- that file it silently falls back to foot.

hl.unbind("SUPER + F") -- was: Full screen
o.bind("SUPER + F", "File manager", { omarchy = "files" })
-- Highlighted path (or the focused window's dir) in Folio / a terminal, opening a
-- file too, see the header of scripts/open-selection.sh.
hl.unbind("SUPER + ALT + F") -- was: Full width
o.bind("SUPER + ALT + F", "Open selection in file manager", "~/me/arch-config/scripts/open-selection.sh files")
o.bind("SUPER + ALT + T", "Open selection in terminal", "~/me/arch-config/scripts/open-selection.sh terminal")
o.bind("SUPER + B", "Browser", browser .. ' --profile-directory="Default"')
o.bind("SUPER + W", "Browser (work)", browser .. ' --profile-directory="Profile 2"')
o.bind("SUPER + N", "Editor", "omarchy-launch-editor")
hl.unbind("SUPER + T") -- was: Toggle window floating/tiling
o.bind("SUPER + T", "Activity", "omarchy-launch-tui btop")
hl.unbind("SUPER + C") -- was: Universal copy
o.bind("SUPER + C", "Element", "uwsm app -- element-desktop")
o.bind("SUPER + Z", "Zed", editor)

hl.unbind("SUPER + CTRL + B") -- was: Bluetooth panel
o.bind("SUPER + CTRL + B", "Beet Repo", editor .. " ~/me/beet")
o.bind("SUPER + CTRL + M", "Beetmash Repo", editor .. " ~/me/beetmash")
hl.unbind("SUPER + CTRL + P") -- was: Power panel
o.bind("SUPER + CTRL + P", "Personal Repo", editor .. " ~/me/personal")
hl.unbind("SUPER + CTRL + O") -- was: Toggle menu
o.bind("SUPER + CTRL + O", "Arch Config Repo", editor .. " ~/me/arch-config")
hl.unbind("SUPER + CTRL + S") -- was: Share
o.bind("SUPER + CTRL + S", "Scratchpad Repo", editor .. " ~/me/scratch")
hl.unbind("SUPER + CTRL + V") -- was: Clipboard manager
o.bind("SUPER + CTRL + V", "Venti Repo", editor .. " ~/me/venti")
o.bind("SUPER + CTRL + Y", "Bevy Repo", editor .. " ~/me/bevy")

-- Emoji picker: SUPER + CTRL + E is left on the Omarchy default, which is now
-- the shell's own picker (omarchy.emojis). The old override pointed at walker
-- with a custom wide-grid theme (stow/walker); quattro removed walker entirely,
-- and the elephant `symbols` provider with it, so there is nothing to point at.

--------------------------------------------------------------------------------
-- WEB APPS
--------------------------------------------------------------------------------
-- located in ~/.local/share/applications
-- URLs no longer need ## escaping: Lua strings aren't parsed for comments.
o.bind("SUPER + M", "YouTube Music", { webapp = "https://music.youtube.com" })
o.bind("SUPER + D", "Discord", { webapp = "https://discord.com/channels/@me" })
hl.unbind("SUPER + G") -- was: Toggle window grouping
o.bind("SUPER + G", "Graphite", { webapp = "https://editor.graphite.art" })
o.bind("SUPER + R", "Docs", { webapp = "https://docs.rs" })

hl.unbind("SUPER + A") -- was: Select all
o.bind("SUPER + A", "ChatGPT", { webapp = "https://chatgpt.com" })

-- o.bind("SUPER + C", "Calendar", { webapp = "https://calendar.google.com" })
o.bind("SUPER + E", "Email", { webapp = "https://gmail.com" })
o.bind("SUPER + Y", "YouTube", { webapp = "https://youtube.com/" })

--------------------------------------------------------------------------------
-- DISABLED OMARCHY DEFAULTS
--------------------------------------------------------------------------------
-- Cursor screen-zoom (default/hypr/bindings/utilities.lua):
--   SUPER CTRL, Z       -> Zoom in (increments cursor:zoom_factor)
--   SUPER CTRL ALT, Z   -> Reset zoom (fully zoom out)
hl.unbind("SUPER + CTRL + Z")
hl.unbind("SUPER + CTRL + ALT + Z")
-- Monitor scaling (default/hypr/bindings/tiling.lua), too easy to hit by accident:
hl.unbind("SUPER + SLASH") -- was: Monitor scaling up
hl.unbind("SUPER + ALT + SLASH") -- was: Monitor scaling down

--------------------------------------------------------------------------------
-- DICTATION (voxtype)
--------------------------------------------------------------------------------
-- Push-to-talk: hold to record, release to transcribe.
-- PAUSE for keyboards that have it (blackboy); INSERT everywhere (silver-fox has no PAUSE).
-- Talking over playback is pointless, so starting a clip also cuts any speech in flight.
-- Quattro adds its own voxtype defaults (F9 push-to-talk, SUPER + CTRL + X toggle).
-- They don't collide with these, so they're left in place as extra entry points.
for _, key in ipairs({ "PAUSE", "INSERT" }) do
  o.bind(key, "Start dictation (push-to-talk)", "~/me/arch-config/scripts/tts.sh stop; voxtype record start")
  o.bind(key, "Stop dictation (push-to-talk)", "voxtype record stop", { release = true })

  -- TEXT-TO-SPEECH (kokoro) — the reverse of dictation.
  -- Toggle: read the highlighted selection aloud; press again to stop.
  -- SHIFT + the dictation keys, so speak/listen sit on the same fingers.
  o.bind("SHIFT + " .. key, "Read selection aloud", "~/me/arch-config/scripts/tts.sh toggle")

  -- CTRL + the same keys reads the last reply from the coding agent in Zed, no highlighting.
  -- Provider-agnostic: it reads the ACP stream tapped by scripts/acp-tee.sh, so it works for
  -- whichever agent the panel is running. Press again to stop.
  o.bind("CTRL + " .. key, "Read last agent reply aloud", "~/me/arch-config/scripts/tts.sh last")
end

--------------------------------------------------------------------------------
-- THEME — toggle between dark (Everforest) and light (Solarized Light)
--------------------------------------------------------------------------------
-- Replace the default Activity binding; btop remains on SUPER + T.
o.rebind("SUPER + SHIFT + T", "Toggle light/dark theme", "~/me/arch-config/scripts/theme-toggle.sh")

--------------------------------------------------------------------------------
-- WEBCAM PHOTO: beside Omarchy's PRINT capture family (screenshot, ALT
-- screenrecording, SUPER color picker, SUPER CTRL OCR); SHIFT + PRINT is free.
--------------------------------------------------------------------------------
o.bind("SHIFT + PRINT", "Webcam photo", "~/me/arch-config/scripts/webcam-snap.sh")

--------------------------------------------------------------------------------
-- PRESENTATION (SUPER ALT P) — modal step-through for demos
--------------------------------------------------------------------------------
-- Enter a submap where page/arrow keys drive the *armed* presentation via
-- ~/me/arch-config/scripts/present (arm one first with `present arm` in a talk's repo).
-- The map is presentation-agnostic; the repo supplies its own present.ts.
-- While in the submap plain Enter/Space/Backspace are captured, so you cannot
-- type: press Esc (or Super+Alt+P again) to leave and type freely.
local function leave_presentation()
  hl.exec_cmd("~/me/arch-config/scripts/present notify-exit")
  hl.dispatch(hl.dsp.submap("reset"))
end

hl.define_submap("presentation", function()
  -- next
  for _, key in ipairs({ "Page_Down", "RIGHT", "RETURN", "SPACE" }) do
    hl.bind(key, hl.dsp.exec_cmd("~/me/arch-config/scripts/present next"), { description = "Next slide" })
  end
  -- prev
  for _, key in ipairs({ "Page_Up", "LEFT", "BACKSPACE" }) do
    hl.bind(key, hl.dsp.exec_cmd("~/me/arch-config/scripts/present prev"), { description = "Previous slide" })
  end
  -- exit presentation mode
  hl.bind("ESCAPE", leave_presentation, { description = "Exit presentation" })
  hl.bind("SUPER + ALT + P", leave_presentation, { description = "Exit presentation" })
end)

o.bind("SUPER + ALT + P", "Presentation step-through", function()
  hl.exec_cmd("~/me/arch-config/scripts/present notify-enter")
  hl.dispatch(hl.dsp.submap("presentation"))
end)

--------------------------------------------------------------------------------
-- PRESENTATION MODE (SUPER ALT SHIFT P) — chromeless desktop for demos
--------------------------------------------------------------------------------
-- The *visual* counterpart to the `present` step-through above: hides the blue
-- window border, zeroes gaps/rounding, and hides the bar so pre-set workspaces
-- read edge-to-edge on a projector. Applies globally; toggle to restore.
o.bind("SUPER + ALT + SHIFT + P", "Presentation mode (chromeless)", "~/me/arch-config/scripts/presentation-mode.sh")

-- Dictation keys from before Alt + Space and Right Alt became the defaults.
-- Remove these lines to give the keys back to applications.
if o.dictation_installed and o.dictation_installed() then
  o.rebind("SUPER + CTRL + X", "Toggle dictation", "omarchy-dictation toggle")
  o.bind_hold("F9", "Start dictation (push-to-talk)", "omarchy-dictation start", "Stop dictation (push-to-talk)", "omarchy-dictation stop")
end

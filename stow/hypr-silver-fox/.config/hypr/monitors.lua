-- Scale, resolution and arrangement are set from the monitor panel in the top
-- bar, as are refresh rate and rotation, and saved for each monitor in
-- ~/.local/state/omarchy/monitors/settings. This file is for what the panel
-- doesn't cover, and it loads after Omarchy's defaults. A choice made in the
-- panel still wins for that monitor, unless the panel's choices are switched
-- off below.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
-- omarchy_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Omarchy picks "auto").
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Omarchy sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Keep a monitor off, such as the phantom output an Apple 6K XDR can show.
-- hl.monitor({ output = "DP-3", disabled = true })

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, a fast rate at a resolution other than the current one, or a scale
-- outside its presets.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- 10-bit color.
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, bitdepth = 10 })

-- Variable refresh rate (0 = off, 1 = always, 2 = fullscreen only, 3 = fullscreen games/video).
-- hl.config({ misc = { vrr = 2 } })

-- Kept from your earlier monitors.lua, which is saved as monitors.lua.bak.1796778071.
-- silver-fox (Dell Precision 7560) — internal 1080p panel + a desk monitor.
--
-- Panel is a BOE 0x08CF, eDP-1, 1920x1080 at 340x190mm (~143 DPI, 16:9). Its
-- only other mode is 1920x1080@48, so there is nothing to choose between; the
-- mode is spelled out rather than left as "preferred" because it doubles as the
-- record of what this machine actually has.
--
-- The GPUs are an Intel TigerLake-H iGPU (drives the compositor on eDP-1) and an
-- NVIDIA RTX A2000 Mobile for CUDA + per-app PRIME render offload, e.g.
--   __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia <app>
-- LIBVA_DRIVER_NAME must NOT be nvidia here. Quattro's nvidia.lua does NOT
-- detect hybrids: it only checks that an NVIDIA GPU exists and then forces the
-- nvidia VA-API driver session-wide, which broke Chrome video (every decoded
-- frame failed to import into Chrome's Intel GL context and the window went
-- blank). envs-device.lua overrides it to iHD; the full story is in there.
--
-- One real difference from the retired XPS, whose dGPU drove no displays at all:
-- here the external ports are SPLIT across the two GPUs. From /sys/class/drm --
--   NVIDIA (card1): HDMI-A-1, DP-1, DP-2, DP-3   <- the physical HDMI + mDP ports
--   Intel  (card2): eDP-1, DP-4, DP-5            <- the panel + USB-C DP-alt
-- so plugging into the HDMI/mDP side wakes the dGPU and keeps it awake, which
-- matters for battery and for the on-battery dGPU-suspend behaviour that voxtype
-- and the TTS server both key off. Prefer USB-C for a projector when on battery.
--
-- There is a second, sharper reason to prefer the Intel side, found on
-- 2026-09-25. An output on the NVIDIA card is not rendered there: Hyprland
-- composites on the Intel iGPU and then BLITS every frame across to the dGPU for
-- scanout, because that is the card the connector is wired to. That blit path is
-- rebuilt from scratch whenever the monitor sleeps and wakes (the log says
-- "Deinitializing secondary renderer on /dev/dri/card1"), and it can come back
-- broken: `EGL (blit): glCheckFramebufferStatus failed: 1282` on every cursor
-- move, with stale unrepainted regions left on screen until something forces
-- full damage. A monitor on DP-4/DP-5 (USB-C DP-alt, Intel side) has no blit at
-- all. See the "rendering corrupts after the monitor sleeps" trap in
-- docs/devices/silver-fox.md.

-- Keep GTK's global scale at 1; the panel's output scale is 1 undocked and 1.5
-- with an external display. Do not use "auto", which picks 1.5 on this panel.
hl.env("GDK_SCALE", "1")

-- Keep the scale expression dynamic: Omarchy's clamshell watcher parses scalar
-- assignments in this file and would otherwise keep restoring the initial 1.
local function update_panel_scale(removed_name, added_name)
  local panel_scale = (added_name and added_name ~= "eDP-1" and added_name ~= "FALLBACK") and 1.5 or 1
  for _, monitor in ipairs(hl.get_monitors()) do
    if monitor.name ~= "eDP-1" and monitor.name ~= "FALLBACK" and monitor.name ~= removed_name then
      panel_scale = 1.5
      break
    end
  end

  hl.monitor({ output = "eDP-1", mode = "1920x1080@60", position = "auto", scale = panel_scale })
end

update_panel_scale()

-- Lua monitor rules need an explicit output refresh when changed outside reload.
-- Queue it after the event, rather than doing synchronous IPC inside Hyprland.
hl.on("monitor.added", function(monitor)
  update_panel_scale(nil, monitor.name)
  hl.exec_cmd("hyprctl -r eval 'do end'")
end)
hl.on("monitor.removed", function(monitor)
  update_panel_scale(monitor.name)
  hl.exec_cmd("hyprctl -r eval 'do end'")
end)

-- Desk monitors, matched by description rather than port so it does not matter
-- which cable or which GPU they land on: HDMI-A-1 on the NVIDIA card over a
-- plain HDMI cable, DP-4 on the Intel side through a USB-C dongle.
--
-- Naming each explicitly is what opts it OUT of the mirror fallback below: a
-- desk monitor is a second desktop, not a duplicate of the laptop panel. A
-- monitor with its own rule never falls through to the empty-output rule,
-- whatever the order here.
--
-- Each is pinned to 0x0 because the leftmost monitor is the primary for synced
-- workspaces (workspaces.lua). Hyprland places explicitly positioned monitors
-- before "auto" ones, so the panel always lands to their right when both are
-- on, and still sits at 0x0 on its own. They are alternatives, one per desk;
-- with two connected at once they would overlap.
local desks = {
  -- Samsung C24F390, 24" 1920x1080@60 at ~92 DPI, moved over from rainbow-cat's
  -- side position on 2026-11-20. scale 1 puts text at near the panel's size at
  -- its docked 1.5 (~95 effective DPI).
  { description = "Samsung Electric Company C24F390", mode = "1920x1080@60", scale = 1 },
  -- Samsung Odyssey G5, 1440p at ~108 DPI. Its fastest 1440p mode depends on
  -- the route: @144 over direct HDMI, @180 over USB-C to DisplayPort, @59.95
  -- through the USB-C to HDMI dongle. "highres" takes the largest advertised
  -- mode and the fastest refresh at it, so every route gets its best. A fixed
  -- "2560x1440@144" is not safe: where @144 is not advertised, Hyprland fell
  -- back to @59.95 at boot but synthesised a custom @144 mode when the output
  -- was re-enabled, past the limit that kept the dongle from advertising it.
  -- scale 1.25 -> a 2048x1152 logical desktop, which divides exactly on both
  -- axes so nothing rounds to a half pixel and blurs, and matches
  -- rainbow-cat's ultrawide so text is the same physical size on both desks.
  { description = "Samsung Electric Company Odyssey G5", mode = "highres", scale = 1.25 },
}

for _, desk in ipairs(desks) do
  hl.monitor({ output = "desc:" .. desk.description, mode = desk.mode, position = "0x0", scale = desk.scale })
end

-- Fallback auto-mirror: any UNKNOWN external plugged in mirrors the internal
-- panel, which is what you want from a projector in a meeting room. The
-- empty-output rule is Hyprland's fallback -- it applies to any monitor without
-- its own rule, so it catches whatever the cable enumerates as (DP-1..DP-5
-- depending on which port and which GPU). eDP-1 and the desk monitors keep their
-- explicit rules above and are not mirrored.
--
-- Hyprland mirroring copies the SOURCE framebuffer and stretches it to fill the
-- target, so a mismatched aspect ratio distorts the image. On the XPS that was a
-- real problem (16:10 3840x2400 panel -> 16:9 projector, squished ~11%) and
-- scripts/silver-fox/present-mirror existed purely to force both ends to 1080p.
-- This panel is natively 16:9 1080p, so the plain rule below already produces a
-- 1:1 image on any 16:9 projector or TV; the script was deleted with the XPS.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1, mirror = "eDP-1" })

-- Keep the panel enabled when the desk monitor connects, including on resume.
-- Super+Ctrl+Delete can still disable it manually. Suspend needs the panel on,
-- so sleep-panel.service (scripts/silver-fox/sleep-panel.sh) clears the manual
-- toggle before sleep and leaves it enabled afterwards.
--
-- A `disabled = true` on eDP-1 here would leave no display at all once
-- unplugged, and omarchy-hyprland-monitor-clamshell re-enables any panel it
-- finds disabled without one of its own flags. So this goes through Omarchy's
-- manual toggle, `omarchy hyprland monitor internal off`, which writes
-- hl.monitor({ output = "eDP-1", disabled = true }) into
-- ~/.local/state/omarchy/toggles/hypr/internal-monitor-disable.lua.
-- default.hypr.toggles loads that directory last, so it lands on top of this
-- file, and the clamshell script leaves the panel alone while that flag and an
-- external monitor are both present. Refusing to disable the only active
-- display is built in. A projector still mirrors the panel.
--
-- Undoing it cannot be left to Omarchy. Its recovery clears the flag only once
-- omarchy-hyprland-monitor-external-active reports no external, and that check
-- counts Hyprland's FALLBACK placeholder, which appears the moment the last real
-- output goes. Unplugging the G5, or the G5 dropping off in standby, therefore
-- left no screen at all. So the removal of a desk monitor turns the panel back
-- on here, only when the flag is set: an unconditional `on` also wakes every
-- output, which would undo a lock's blanking.
local function is_desk(monitor)
  for _, desk in ipairs(desks) do
    if monitor.description:sub(1, #desk.description) == desk.description then
      return true
    end
  end
  return false
end

hl.on("monitor.removed", function(monitor)
  if is_desk(monitor) then
    hl.exec_cmd("omarchy-hyprland-toggle-enabled internal-monitor-disable && omarchy-hyprland-monitor-internal on")
  end
end)

-- Closing the lid DOES need something configured, contrary to what this comment
-- claimed until 2026-09-25. logind reports Docked while an external display is
-- connected and HandleLidSwitchDocked defaults to ignore, so the lid close
-- itself is harmless -- but logind does not then forget the closed lid. It
-- installs a repeating re-check timer and re-asks "still docked?" roughly every
-- 30s for as long as the lid stays shut. Locking the screen turns the display
-- off, this monitor drops HDMI hot-plug detect a few seconds later, and the next
-- re-check finds no external display and applies HandleLidSwitch (stock default:
-- suspend). So locking the machine slept it, and an unattended agent run died at
-- the idle lock. files/systemd/logind.conf.d/30-lid-external-power.conf fixes it
-- with HandleLidSwitchExternalPower=ignore, installed by `just install-logind`.
-- Undocked and on battery the lid still suspends, which is what you want for a
-- laptop going into a bag.
--
-- The rest still holds: omarchy-system-lid-close skips the lock while docked,
-- and Hyprland's switch:on:Lid Switch bind runs omarchy-hyprland-monitor-clamshell,
-- which disables eDP-1 for as long as the lid is shut.

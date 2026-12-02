## 2026-11-27 Thunderbird preferences and encrypted accounts (from rainbow-cat)

Thunderbird now has shared stowed preferences and a point-in-time account snapshot in `secrets.toml`, see `stow/thunderbird/README.md`. The snapshot contains five mail accounts and their saved logins, calendar and remote address-book configuration. Restore uses age directly, without building Beet. No individual password is printed or put in an environment variable.

Account restoration and the idempotent second setup run completed on silver-fox. Thunderbird is open using `~/.thunderbird/arch-config`, with five mail accounts, 15 saved login records, six calendar configurations and five remote address-book configurations. All five mail accounts fetched folders, and inbox messages loaded without a password prompt. The previous `~/.config/thunderbird` profiles remain untouched.

The first launch created a separate empty `default-release` profile because this installation had no entry in the new profile registry. After closing that instance, rerunning `just setup-thunderbird --new-profile` registered the restored profile against the installation. A subsequent normal launch was verified to use `arch-config`.

- [ ] In the open Thunderbird window, confirm the expected remote calendar events and address-book contacts are available. Their configurations are restored, but their contents have not been verified. Resolve any authentication prompt in Thunderbird without printing credentials.

Verified `~/.thunderbird` is a real directory and `~/.thunderbird/arch-config/user.js` links to the shared stowed file with `mailnews.headers.sendUserAgent = false`. Never print decrypted snapshot contents while verifying. Local-only mail, calendar events and OpenPGP keys are outside this snapshot and remain in any previous profile.

## 2026-12-01 audio and video dev (from rainbow-cat)

A dev machine now gets beet_av's build dependencies and what beet's audio rig needs, a v4l2loopback module whose control device the user can write, and speech-dispatcher, see the header of `scripts/install-av-dev.sh`.

- [ ] (ask first) `just install-av-dev`, installs the packages (with the headers of every installed kernel, so DKMS builds v4l2loopback for each), installs the three files under `files/av/` into `/etc`, loads the module and checks `/dev/v4l2loopback` is writable; needs the sudo password.

Verify `lsmod | grep v4l2loopback` lists it with no devices (`ls /dev/video*` unchanged), `test -w /dev/v4l2loopback` succeeds as the user, and `spd-say --version` runs.

## 2026-12-03 Nautilus copy paths shortcut (from rainbow-cat)

`Ctrl+Alt+C` in Nautilus copies selected local paths as plain text.

- [ ] `just stow-nautilus`, links the shortcut and its script without replacing other Nautilus files.
- [ ] If Nautilus is running, use `nautilus --quit` once any file operations finish, then reopen it. Nautilus reads its script shortcuts once per process.

Verify by selecting two local files in Nautilus, pressing `Ctrl+Alt+C`, and pasting into a text editor. Expect one absolute path per line.

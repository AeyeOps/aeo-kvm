# Changelog

All notable changes to this project will be documented in this file.

## [0.5.0] - 2026-12-01

### Added
- macOS only: `aeo-kvm refresh-tv` finds the TV and saves its current IP without
  registering or sending a command, so it never shows a pairing prompt or
  changes the input. The TV input still changes only on a button press.
  Linux and Windows are unchanged: they find the TV on each button press.
- The macOS installer loads the LaunchAgent `com.aeo.kvm.refresh-tv`. It
  checks after each boot, then every 30-60 minutes (random) while the TV is
  found and every 120 minutes while it is off or out of reach, so a DHCP address
  change is usually saved before the next button press. Wakes that are not due
  exit without network traffic.
- GitHub Actions (`.github/workflows/build.yml`) tests, builds, smoke-tests
  and packages all five targets on every pull request and push to `main`. A
  pushed `vX.Y.Z` tag matching `pyproject.toml` creates a draft release with
  the packages and `SHA256SUMS`.
- `scripts/package-release.sh` produces the release archives locally, in the
  same layout as v0.4.0.
- `build/setup.sh --no-deploy` builds without deploying.

### Changed
- Every native hidapi library comes from one pinned release (0.14.0). The
  macOS library is built from source as a universal binary that loads on
  macOS 11 or later, replacing Homebrew's host-only copy, and every Mac build
  produces both `macos-arm64` and `macos-x64`. `make macos` installs `cmake`
  instead of `hidapi`.
- The macOS log moved from `/tmp/aeo-kvm.log` to `~/Library/Logs/aeo-kvm.log`,
  which survives restarts. The root keyboard helper writes there once it is
  reinstalled.

## [0.4.0] - 2026-11-01

### Fixed
- macOS installation and upgrades now build both Switch apps, reset only their
  stale Input Monitoring grants, and request new entries before opening the
  settings pane. Users still enable both switches, but no longer need to
  remove and manually re-add the apps after replacement.
- Packaged installation and `make macos` share that setup flow. Existing TV
  configuration, pairing, and Options+ button paths are preserved.
- App signing and LaunchServices registration failures stop setup visibly
  instead of continuing with unusable permission identities.

### Added
- macOS `request-input-monitoring` mode calls `IOHIDRequestAccess` directly
  without loading HID or TV switching code.

## [0.3.2] - 2026-11-01

### Fixed
- TV address recovery across routers and NAT: configure `discoverySubnet` in
  `tv-keys.json` to find the saved WebOS TV identity over TCP after DHCP changes
  its address. Connect once at the current IP after upgrading to learn its
  `deviceUUID`. The pairing key is preserved and the recovered IP is saved
  after registration.
- Cached addresses and SSDP candidates are checked against the saved TV
  identity before sending the pairing key. A subnet search never pairs with
  or switches another TV.
- TV commands require their matching successful response. A connection that
  closes before confirmation now reports failure instead of remaining pending.
- Package metadata and the README version now match `pyproject.toml`; macOS
  app wrapper versions are read from that canonical version.
- macOS packages include the wrapper, keyboard-helper, and button-binding
  scripts referenced by their installer. Updates replace executable files
  with fresh inodes so macOS does not reuse cached signatures from old files.
- Regenerated dependency metadata removes the obsolete `node-hid` lockfile;
  the current Bun FFI implementation has no package dependencies.

### Added
- Live TV regression coverage for identity learning, stale-address recovery,
  pairing-key preservation, and rejection of a mismatched identity.

## [0.3.1] - 2026-07-13

Completes the third-host rollout on the Linux side: the Forward Button →
MacBook trigger now works out of the box.

### Fixed
- Linux installer now diverts the M750 trigger buttons (Back `0x53`, Forward
  `0x56`) in Solaar's `config.yaml` while Solaar is stopped. Previously it
  wrote the rules but never diverted the keys, so on a machine without a
  manual divert the button presses never reached Solaar rules and the
  triggers were silently inert.
- `uninstall-linux.sh` removed the wrong directory (`/opt/aeo/kvm` instead of
  `/opt/aeo-kvm`), leaving the installed binary behind.
- Uninstall now stops Solaar before removing rules (rules only unload on a
  full restart), reverts the trigger-button diverts (a diverted key with no
  rule is a dead button), and restarts Solaar.

## [0.3.0] - 2026-07-04

macOS is now a fully working third KVM host: one M750 button press switches
mouse, keyboard, and the LG TV input, validated end-to-end in all three
directions (Mac→Linux, Mac→Windows, and back from both).

### Added
- macOS-side return switching via Logi Options+: M750 Back button →
  `Switch to Windows.app`, Forward button → `Switch to Linux.app`.
  `scripts/macos-make-apps.sh` wraps the per-target executables in minimal
  `.app` bundles (Options+ "Open application" requires a `.app`, and the TCC
  Input Monitoring grant must land on the exact process that opens the HID
  device), and `scripts/macos-optionsplus-bind.py` binds the buttons by
  editing Options+' `settings.db` directly — idempotent, backed up, restarts
  the Options+ agent and verifies it actually came back up.
- macOS root keyboard helper: the K950 refuses `hid_open` from non-root
  processes (kIOReturnNotPrivileged — an anti-keylogger wall beyond TCC), so
  keyboard setHost runs through a root-owned copy at
  `/usr/local/libexec/aeo-kvm/aeo-kvm-kbd`, invoked via passwordless
  `sudo -n` whitelisted for exactly three commands in `/etc/sudoers.d/aeo-kvm`.
  Installed by `scripts/macos-install-kbd-helper.sh` (admin password once).
- `make macos` (`scripts/macos-lifecycle.sh`): one-command lifecycle that
  installs prerequisites (bun, hidapi), builds, installs to
  `~/.local/share/aeo-kvm/` (no sudo), and (re)builds the `.app` wrappers when
  they are stale — warning that rebuilt wrappers need their Input Monitoring
  grants re-added (TCC pins the grant to the code signature).
- TV control from a NAT'd host: `tv-keys.json` accepts a manually seeded
  `"ip"` — the cached-IP path (TCP connectivity check to port 3001) runs
  before SSDP, so a Mac behind a travel router, where multicast discovery
  can't cross the NAT, still switches the TV over WebOS/IP.
- `scripts/macos-hid-diag.ts`: standalone HID open/enumerate diagnostic.
- `build/setup.sh` now builds a macOS (`bun-darwin-arm64`) target and obtains
  `libhidapi.dylib` via Homebrew.
- ioreg-confirmed that macOS exposes the `0xFF43` HID++ interface on both the
  K950 and M750, and the M750's 5 buttons as standard usages — so the switch
  can reach both devices and the buttons are bindable.
- Windows-side `switch-to-macbook` target for Logitech host slot 3 and LG TV `HDMI_4`.
- Windows installer creates `switch-to-macbook.exe` for Logi Options+ Smart Actions.
- Linux installer maps Forward Button to `switch-to-macbook` while keeping Back Button mapped to Windows.

### Changed
- `build/setup.sh` is now environment-conditional: it builds only the platforms
  whose native hidapi library can be produced on (or already exists for) the
  current host, and skips the rest with a log line. Adds `--mac-only`; portable
  sha256 (`shasum` on macOS).
- On macOS, `build/setup.sh` can now build the **Linux** target too: when Apple's
  `container` CLI is present it compiles `libhidapi-hidraw.so.0` inside a
  throwaway Ubuntu container VM, so a Mac can produce all three packages. The
  container service is managed transiently via the Apple `container` CLI (not
  brew) — started only if down and stopped afterward only if the build started
  it. Falls back to the skip message if `container` isn't installed.
- `findLibPath` (hidapi-ffi) resolves `libhidapi.dylib` and the Homebrew path on
  macOS.

## [0.2.0] - 2026-01-18

### Fixed
- SSDP auto-discovery now works on Windows with Hyper-V (explicit interface binding)
- TV IP auto-updates when DHCP lease changes

### Added
- TV operation logging to file (visible in aeo-kvm.log)
- Windows deployment via SSH in build script
- Helper script: `scripts/get-windows-logs.sh`

### Changed
- Build script deploys to Windows via SCP+SSH instead of shared folder
- Improved network interface selection (skips VPN adapters)

## [0.1.0] - 2026-01-11

### Added
- Initial release
- Cross-platform support (Linux x64/arm64, Windows x64)
- HID++ 2.0 protocol implementation for Logitech device switching
- LG WebOS TV control via native WebSocket
- Self-extracting Windows installer with embedded DLL
- Linux installer with Solaar rules configuration
- Comprehensive logging for debugging

### Technical
- Bun FFI integration with hidapi for cross-platform HID access
- SW_ID filtering for reliable device communication alongside Solaar
- UTF-32/UTF-16 wchar_t handling for cross-platform FFI

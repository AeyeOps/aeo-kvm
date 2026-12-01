# aeo-kvm

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.4.0-green.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%20%7C%20macOS-lightgrey.svg)](#requirements)

Software KVM switch for Logitech multi-host devices and LG WebOS TVs.

## The Problem

Modern multi-host keyboards and mice (like Logitech's K950/M750) let you pair with multiple computers and switch between them. Modern smart TVs have multiple HDMI inputs for different machines. But switching requires multiple manual steps: press device buttons, change TV input, wait for reconnection.

## The Solution

aeo-kvm coordinates all switching in one action:

1. **Mouse button press** triggers the switch (via Solaar on Linux, Logi Options+ on Windows and macOS)
2. **HID++ commands** switch Logitech devices to the target host
3. **WebSocket commands** switch LG TV to the corresponding HDMI input

Result: press one button, everything switches together.

## Architecture

```
                    +-----------------+
                    |   LG TV (HDMI)  |
                    +-----------------+
                             |
         +-------------------+-------------------+-------------------+
         |                   |                   |
    HDMI_2              HDMI_3              HDMI_4
   (Linux)            (Windows)           (MacBook)

    +------------------+    +------------------+
    | Logi K950        |    | Logi M750 L      |
    | Host 1: Windows  |    | Host 1: Windows  |
    | Host 2: Linux    |    | Host 2: Linux    |
    | Host 3: MacBook  |    | Host 3: MacBook  |  <-- Back/Forward triggers
    +------------------+    +------------------+
```

## Requirements

**Build:**
- [Bun](https://bun.sh) runtime
- Linux host builds Linux + Windows; macOS builds **all three** —
  Mac natively, Windows via download, and Linux inside an Apple
  [`container`](https://github.com/apple/container) VM (`brew install container`,
  optional; only needed to build the Linux target from a Mac)
- First build: sudo access for Linux deps (cmake, libudev-dev, etc.) on a Linux
  host; on macOS, `cmake` from Homebrew builds `hidapi` from source and the
  Linux lib builds in the container (both no sudo)

**Runtime:**
- Linux: [Solaar](https://pwr-solaar.github.io/Solaar/) for button diversion
- Windows: Logi Options+ for button binding
- macOS: **Logi Options+** for button binding — the M750 Back/Forward buttons
  open the bundled `Switch to Windows.app` / `Switch to Linux.app` wrappers,
  each of which needs an **Input Monitoring** grant (System Settings →
  Privacy & Security). Keyboard switching additionally uses a root-owned
  helper installed once with `scripts/macos-install-kbd-helper.sh`.
- LG WebOS TV with "IP Control" enabled

> **TV pairing (all platforms, first run):** the first switch auto-discovers the
> TV over SSDP and the TV shows a pairing prompt — accept it once. The client key
> is saved to `tv-keys.json`, so later switches are silent. If the host can't
> see the TV via SSDP (e.g. a Mac behind a travel-router NAT), seed the TV's IP
> in `tv-keys.json` (`{"ip": "..."}`) — the cached IP is always tried first.
> For recovery across a router after DHCP changes the TV's address, also set
> `discoverySubnet` to the TV's IPv4 network in CIDR notation and connect once
> at its current address. The saved TV identity is then used for TCP discovery.

### Supported Devices

**Tested:**
- Logitech K950 keyboard
- Logitech M750 L mouse

**Should work:** Any Logitech device supporting HID++ 2.0 with multi-host (CHANGE_HOST feature 0x1814).

**Note:** Devices must be connected via **Bluetooth**, not USB receiver. The Bolt/Unifying receivers don't expose HID++ over the host USB interface.

## Quick Start

1. **Build** from source (see [Building](#building) below); on macOS, `make macos` does steps 1–2 and 4
2. **Run installer** for your platform (`install.sh` or `aeo-kvm-installer.exe`)
3. **Accept TV pairing** prompt on first run
4. **Configure trigger** button in Solaar (Linux) or Logi Options+ (Windows; on macOS `scripts/macos-optionsplus-bind.py` writes the bindings for you)

## Building

```bash
make build    # Build every platform this host can + auto-deploy
make clean    # Remove dist/
```

The build is environment-conditional — each platform is built only when its
native hidapi library can be produced on (or already exists for) the current
host: Linux `.so` needs a Linux host, macOS `.dylib` needs a macOS host
(cmake), Windows `.dll` downloads on any host. Restrict with
`--linux-only` / `--windows-only` / `--mac-only`; add `--no-deploy` to build
without deploying. Every native library comes from one pinned hidapi release
(`HIDAPI_TAG` in `build/setup.sh`). The macOS library is universal (arm64 +
x86_64, macOS 11+), so a Mac build produces both `macos-arm64` and `macos-x64`.

**Building all three from a Mac:** with Apple's [`container`](https://github.com/apple/container)
installed (`brew install container`, macOS 26+ / Apple Silicon), `make build` on
a Mac also produces the Linux package — the `libhidapi-hidraw.so.0` is compiled
inside a throwaway Ubuntu container VM, then the binary cross-compiles via Bun. No
Linux host required.

**How each target is built (one script, two hosts):** there is a single build
script — `build/setup.sh` — shared by both build *hosts* (macOS and Linux); it
gates on `uname -s`. Windows is a build *target*, not a host: its
`aeo-kvm-installer.exe` is cross-compiled by that same script
(`bun build --target=bun-windows-x64`), and the Windows install logic lives in
`src/windows-installer.ts`, compiled *into* the exe as a runtime self-extractor
(it embeds the DLL and installs to `%LOCALAPPDATA%`). Windows never runs a build
itself — there is no separate Windows build script.

| Build host | Produces                | Linux `.so` source          |
|------------|-------------------------|-----------------------------|
| macOS      | macOS + Windows + Linux | Apple `container` Ubuntu VM |
| Linux      | Linux + Windows         | cmake on the host           |
| Windows    | *(not a build host)*    | —                           |

Output:
```
dist/
├── linux-arm64/
│   ├── aeo-kvm
│   ├── libhidapi-hidraw.so.0
│   └── install.sh
├── macos-arm64/
│   ├── aeo-kvm
│   ├── libhidapi.dylib
│   └── install.sh
└── windows-x64/
    └── aeo-kvm-installer.exe   # Self-extracting, DLL embedded
```

Build auto-deploys (skip with `--no-deploy`):
- Linux: `/opt/aeo-kvm/`
- Windows: via SSH to `%LOCALAPPDATA%\aeo-kvm\`
- macOS: prints the `install.sh` command (or run `make macos` for the full lifecycle)

### Release builds (GitHub Actions)

`.github/workflows/build.yml` runs on every pull request, push to `main` and
manual run: `bun test`, then all five packages (linux-x64, linux-arm64,
macos-arm64, macos-x64, windows-x64), each smoke-tested without switching, with
macOS signatures and library architectures verified.

To release: set the version in `pyproject.toml` (plus `package.json`, the README
badge and a `CHANGELOG.md` section), merge, then push a matching tag:

```bash
git tag v0.5.0 && git push origin v0.5.0
```

The workflow builds the same packages and creates a **draft** GitHub release
with them, `SHA256SUMS` and the changelog section as notes. Review and publish
it. To package locally instead: `./build/setup.sh --no-deploy && scripts/package-release.sh`
(output in `release/`). CI does not run the live TV tests, physical switching,
or the macOS install and Input Monitoring flow.

## Installation

Versioned packages are available from [GitHub Releases](https://github.com/AeyeOps/aeo-kvm/releases).
Extract the archive for your OS and architecture, then run its `install.sh`;
Windows uses the standalone installer executable. macOS packages also include
the helper scripts referenced below and the canonical version metadata.

### Linux

```bash
cd dist/linux-arm64   # or linux-x64
./install.sh
```

The installer:
- Copies files to `/opt/aeo-kvm/`
- Configures Solaar rules for Back Button → switch-to-windows and Forward Button → switch-to-macbook
- Diverts both trigger buttons in Solaar's config (required for the rules to fire; Solaar must have seen the mouse once so the device entry exists)
- Sets up Solaar autostart and restarts Solaar

**First run:** Your TV will display a pairing prompt - accept it. The client key is saved to `tv-keys.json` for future use.

### Windows

1. Run `aeo-kvm-installer.exe` (or build auto-deploys via SSH)
2. Edit `%LOCALAPPDATA%\aeo-kvm\tv-keys.json` with your TV's IP (or let SSDP auto-discover)
3. Configure Logi Options+:
   - Smart Actions → Create action
   - Back Button → Open Application
   - Path: `%LOCALAPPDATA%\aeo-kvm\aeo-kvm.exe`
   - (No arguments needed - defaults to switch-to-linux)
   - For Windows-to-MacBook, bind the adjacent button to `%LOCALAPPDATA%\aeo-kvm\switch-to-macbook.exe`

**First run:** Your TV will display a pairing prompt - accept it. The client key is saved for future use.

### macOS

One command does the build + install (prerequisites → build → install → `.app` wrappers):

```bash
make macos
```

It installs `bun` and `cmake` (Homebrew), builds hidapi and the native binary, installs to
`~/.local/share/aeo-kvm/` (**no sudo**), and builds the `Switch to Windows.app` /
`Switch to Linux.app` wrappers that Logi Options+ launches. The packaged
`bash install.sh` uses the same app and permission setup.

Every installation or upgrade replaces and signs both apps, clears only their
old Input Monitoring grants, and launches each in permission-request mode.
System Settings opens to Input Monitoring: enable **Switch to Windows** and
**Switch to Linux**. No manual removal, file browsing, or re-adding is needed.
This setup requests permission without switching the keyboard, mouse, or TV.
Existing TV configuration and Options+ bindings are preserved.

The installer also loads the LaunchAgent `com.aeo.kvm.refresh-tv`, which keeps
the TV's saved IP current: it checks after each boot, then every 30-60 minutes
(random) while the TV is found and every 120 minutes while it is off or out of
reach. It never sends the TV a command: the input changes only on a button press.

Two additional steps for a new installation:

1. **Keyboard root helper** (admin password once):
   `bash scripts/macos-install-kbd-helper.sh` — the K950 keyboard can only be
   opened by root (macOS blocks non-root keyboard HID access), so keyboard
   switching runs through a root-owned helper whitelisted for exactly three
   commands in `/etc/sudoers.d/aeo-kvm`.
2. **Bind the buttons**: `python3 scripts/macos-optionsplus-bind.py` writes
   M750 Back → Switch to Windows / Forward → Switch to Linux directly into
   Logi Options+' settings (backed up first) and restarts its agent.

First button press: accept the pairing prompt on the LG TV. If the Mac can't
reach the TV via SSDP (router/NAT between them), seed the TV IP in
`~/.config/aeo-kvm/tv-keys.json` (`{"ip": "..."}`). Full setup, permissions,
gotchas, and validation: [`docs/macos-trigger-setup.md`](docs/macos-trigger-setup.md).

## Usage

```bash
aeo-kvm switch-to-linux     # HDMI_2 + devices to Host 2
aeo-kvm switch-to-windows   # HDMI_3 + devices to Host 1
aeo-kvm switch-to-macbook   # HDMI_4 + devices to Host 3
aeo-kvm refresh-tv          # macOS only: find the TV and save its current IP (never switches)
aeo-kvm refresh-tv --if-due # macOS only: same, when the adaptive schedule is due (LaunchAgent)
aeo-kvm --verbose ...       # Show HID++ communication
```

### Configuration

**TV Config** (`tv-keys.json`):
- Linux: `~/.config/aeo-kvm/tv-keys.json`
- macOS: `~/.config/aeo-kvm/tv-keys.json`
- Windows: `%LOCALAPPDATA%\aeo-kvm\tv-keys.json`

```json
{"ip": "192.168.1.100", "key": "your-client-key"}
```

The TV's WebOS `deviceUUID` is saved automatically after registration. A
cached address must identify that same TV before the pairing key is sent.
Without `discoverySubnet`, an unavailable cached address triggers SSDP discovery.

When multicast cannot reach the TV (for example, behind a travel router), add
`"discoverySubnet": "10.0.0.0/24"` using the **TV's network**, not the VM or
travel-router subnet. Keep the existing `ip` and `key`. Connect once at the
current TV address so its identity can be learned. On later address changes,
aeo-kvm searches that subnet over TCP, matches the saved `deviceUUID`, and
updates `ip` after successful registration. Discovery sends no pairing key or
input commands to other devices. If no match is found, the saved config stays
unchanged and the TV operation reports failure. Subnet recovery can take longer
than a normal cached connection; subsequent switches use the recovered address.

**Device Config** (edit `src/hid-ffi.ts` if needed):
```typescript
const DEVICES: Record<string, { linux_host: number; windows_host: number; macbook_host: number }> = {
  K950: { linux_host: 1, windows_host: 0, macbook_host: 2 },  // host indices are 0-based
  M750: { linux_host: 1, windows_host: 0, macbook_host: 2 },
};
```

**HDMI Inputs** (requires rebuild to change):

Hardcoded in the `TV_INPUT` map in `src/main-ffi.ts` — edit and rebuild to use
different inputs:
```typescript
const TV_INPUT: Record<string, string> = {
  linux: "HDMI_2",
  windows: "HDMI_3",
  macbook: "HDMI_4",
};
```

## How It Works

**HID++ Protocol:** Bun FFI calls hidapi directly to send Logitech HID++ 2.0 commands. Uses SW_ID filtering to coexist with Solaar without interference.

**LG WebOS:** Native WebSocket connection to the TV's ssap:// API. First connection requires accepting pairing prompt on TV. Client key stored in `~/.config/aeo-kvm/tv-keys.json`.

**Cross-platform:** Single TypeScript codebase compiles to native executables via Bun.

## Troubleshooting

**Permission denied on Linux:**
```bash
sudo usermod -aG plugdev $USER
# Log out and back in
```

**Device not switching:**
- Use `--verbose` to see HID++ traffic
- Wake device first (press key/move mouse)
- Ensure Bluetooth connection (not USB receiver)

**TV not responding:**
- SSDP auto-discovers TV if cached IP fails
- Enable: Settings → Connection → Mobile Connection Management → IP Control
- First run: accept pairing prompt on TV
- Check logs: Linux `/tmp/aeo-kvm.log`, macOS `~/Library/Logs/aeo-kvm.log`, Windows `%LOCALAPPDATA%\aeo-kvm\aeo-kvm.log`

## License

MIT

## Contributing

Issues and PRs welcome at [github.com/AeyeOps/aeo-kvm](https://github.com/AeyeOps/aeo-kvm).

**Development requirements:**
- [Bun](https://bun.sh) runtime
- Linux or macOS build host (Windows is a cross-compiled target)
- First build on a Linux host installs system dependencies via sudo

**Build:**
```bash
make build    # Builds every platform this host can + auto-deploy
make dev ARGS="switch-to-linux --verbose"  # Test locally
```

**Live TV regression tests:** run from a Linux/macOS host where no background
KVM trigger is using its config, with an existing pairing key in `tv-keys.json`:

```bash
AEO_KVM_LIVE_TV=1 \
AEO_KVM_TEST_TV_IP=10.0.0.239 \
AEO_KVM_TEST_SUBNET=10.0.0.0/24 \
AEO_KVM_TEST_STALE_IP=10.0.0.248 \
bun test tests/tv-live.test.ts
```

On macOS, stop the TV address refresh first so it cannot rewrite `tv-keys.json`
mid-run (`launchctl bootout gui/$(id -u)/com.aeo.kvm.refresh-tv`), and rerun
`bash install.sh` or `launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.aeo.kvm.refresh-tv.plist` afterward.

Supply the TV's current address, its actual subnet, and a different stale
address. The tests learn identity, recover the stale address, and reject a
mismatched identity against the real TV. They temporarily edit the local TV
config, restore its original bytes afterward, reselect the current HDMI input,
and verify the TV's foreground input. They do not switch mouse or keyboard hosts.
Without `AEO_KVM_LIVE_TV=1`, these hardware tests are skipped.

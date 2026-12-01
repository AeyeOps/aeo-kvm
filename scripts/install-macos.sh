#!/bin/bash
set -euo pipefail

[ "$(uname -s)" = "Darwin" ] || { echo "[ERROR] macOS only"; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.local/share/aeo-kvm"

echo "[Install] AEO-KVM macOS Setup"
echo "  Source: $SCRIPT_DIR"
echo "  Target: $INSTALL_DIR"
echo ""

for f in aeo-kvm switch-to-windows switch-to-linux libhidapi.dylib pyproject.toml scripts/macos-make-apps.sh; do
    if [ ! -f "$SCRIPT_DIR/$f" ]; then
        echo "[ERROR] $f not found in $SCRIPT_DIR (run this from dist/macos-*/)"
        exit 1
    fi
done

mkdir -p "$INSTALL_DIR"
for f in aeo-kvm switch-to-windows switch-to-linux libhidapi.dylib; do
    cp -f "$SCRIPT_DIR/$f" "$INSTALL_DIR/$f.new"
    mv -f "$INSTALL_DIR/$f.new" "$INSTALL_DIR/$f"
done
chmod +x "$INSTALL_DIR/aeo-kvm" "$INSTALL_DIR/switch-to-windows" "$INSTALL_DIR/switch-to-linux"
echo "[Install] Binary + switch-to-* + dylib -> $INSTALL_DIR/"

# TV address refresh: keeps tv-keys.json pointing at the TV's current IP. launchd wakes
# `aeo-kvm refresh-tv --if-due` every 5 minutes; it checks after each boot, then every
# 30-60 minutes (random) while the TV is found and every 120 minutes while it is not.
# It never registers with the TV or switches its input; the input changes only on a
# button press.
AGENT_LABEL="com.aeo.kvm.refresh-tv"
AGENT_PLIST="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$AGENT_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$INSTALL_DIR/aeo-kvm</string>
        <string>refresh-tv</string>
        <string>--if-due</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>StartInterval</key><integer>300</integer>
    <key>ProcessType</key><string>Background</string>
    <key>StandardOutPath</key><string>/dev/null</string>
    <key>StandardErrorPath</key><string>$HOME/Library/Logs/aeo-kvm-refresh-tv.err.log</string>
</dict>
</plist>
PLIST
plutil -lint "$AGENT_PLIST" >/dev/null
if launchctl print "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1; then
    launchctl bootout "gui/$(id -u)/$AGENT_LABEL"
fi
# bootstrap right after bootout can fail transiently; retry briefly, then stop visibly
for attempt in 1 2 3 4 5; do
    if out=$(launchctl bootstrap "gui/$(id -u)" "$AGENT_PLIST" 2>&1); then break; fi
    if [ "$attempt" = 5 ]; then echo "[ERROR] launchctl bootstrap $AGENT_PLIST failed: $out"; exit 1; fi
    sleep 1
done
echo "[Install] TV address refresh -> $AGENT_PLIST (after boot, then 30-60 min / 120 min if TV off; never switches the TV)"

bash "$SCRIPT_DIR/scripts/macos-make-apps.sh"

echo ""
echo "============================================================"
echo " AEO-KVM macOS installed — permission approval required"
echo "============================================================"
echo ""
echo " Installed to: $INSTALL_DIR  (no sudo, survives restart)"
echo " TV address refresh: LaunchAgent $AGENT_LABEL (never switches the TV)"
echo " Log: ~/Library/Logs/aeo-kvm.log"
echo ""
echo " Enable Switch to Windows and Switch to Linux in the Input Monitoring"
echo " settings opened above. The installer refreshed both permission entries."
echo ""
echo " One-time setup if not already configured:"
echo "   1. Install the root keyboard helper (admin password once; the K950"
echo "      only opens for root):"
echo "        bash \"$SCRIPT_DIR/scripts/macos-install-kbd-helper.sh\""
echo "   2. Bind M750 Back -> Switch to Windows, Forward -> Switch to Linux:"
echo "        python3 \"$SCRIPT_DIR/scripts/macos-optionsplus-bind.py\""
echo "   3. First switch: accept the pairing prompt on the LG TV. If SSDP can't"
echo "      reach the TV (router/NAT), seed ~/.config/aeo-kvm/tv-keys.json"
echo "      with {\"ip\": \"<tv-ip>\"}."
echo "============================================================"

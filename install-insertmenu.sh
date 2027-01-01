#!/bin/bash
# Linux Insert Menu for Googlebook installer.
# Run inside the Linux Terminal environment: bash install-insertmenu.sh
set -e
cd "$(dirname "$0")"

echo "== Linux Insert Menu installer =="

# 0. wireless debugging must be reachable
PORTFILE="/mnt/android/Documents/Sleep Guard/adb-port.txt"
ADB="$HOME/platform-tools/adb"
if [ ! -x "$ADB" ]; then
  echo "ERROR: $ADB not found. Install the Android platform tools first" \
       "(the same setup the other Googlebook Linux projects use)."
  exit 1
fi
HOSTPORT=""
if [ -f "$PORTFILE" ]; then
  HOSTPORT=$(awk '{print $1}' "$PORTFILE" 2>/dev/null)
fi
if [ -z "$HOSTPORT" ]; then
  echo "Wireless debugging port not found in the Sleep Guard port file."
  echo "Open the Wireless debugging screen on GooglebookOS and type what it shows."
  read -r -p "host:port (for example 192.0.2.10:39000): " HOSTPORT
fi
"$ADB" connect "$HOSTPORT" >/dev/null 2>&1 || true
if ! "$ADB" -s "$HOSTPORT" shell true 2>/dev/null; then
  echo "ERROR: cannot reach GooglebookOS at $HOSTPORT."
  echo "Check that wireless debugging is on and paired (adb pair host:port)."
  exit 1
fi
echo "adb channel: $HOSTPORT"

# 1. build the keyboard synthesizer natively (x86_64 both sides)
echo "building the keyboard synthesizer..."
gcc -O2 -static -o /tmp/ib-vkey host/vkey.c
echo "built."

# 2. push the host-side pieces
echo "installing the GooglebookOS pieces..."
"$ADB" -s "$HOSTPORT" push /tmp/ib-vkey /data/local/tmp/vkey2 >/dev/null
"$ADB" -s "$HOSTPORT" push host/ibdaemon.sh /data/local/tmp/ibdaemon.sh >/dev/null
"$ADB" -s "$HOSTPORT" push host/ibkill.sh /data/local/tmp/ibkill.sh >/dev/null

# 3. install the Android app (prebuilt apk next to this script, or build your own)
APK=""
for c in InsertBridge.apk android-app/InsertBridge.apk; do
  [ -f "$c" ] && APK="$c" && break
done
if [ -z "$APK" ]; then
  echo "ERROR: InsertBridge.apk not found next to this installer."
  echo "Download it from the Releases page or build it with android-app/build.sh."
  exit 1
fi
"$ADB" -s "$HOSTPORT" push "$APK" /data/local/tmp/ib.apk >/dev/null
"$ADB" -s "$HOSTPORT" shell 'pm install -r /data/local/tmp/ib.apk' >/dev/null
echo "app installed."

# 4. enable the accessibility service
SVC="local.insertbridge/local.insertbridge.InsertBridgeService"
CUR=$("$ADB" -s "$HOSTPORT" shell 'settings get secure enabled_accessibility_services' 2>/dev/null | tr -d '\r')
case "$CUR" in
  *insertbridge*) ;;
  null|'') "$ADB" -s "$HOSTPORT" shell "settings put secure enabled_accessibility_services '$SVC'" ;;
  *) "$ADB" -s "$HOSTPORT" shell "settings put secure enabled_accessibility_services '$CUR:$SVC'" ;;
esac
"$ADB" -s "$HOSTPORT" shell 'settings put secure accessibility_enabled 1' 2>/dev/null
echo "accessibility service enabled."

# 5. install the supervisor and its startup hooks
mkdir -p ~/bin/insertbridge-host ~/.config/autostart
cp linuxd/insertbridge-supervisor.sh ~/bin/
chmod +x ~/bin/insertbridge-supervisor.sh
cp host/ibdaemon.sh ~/bin/insertbridge-host/
cp host/vkey.c ~/bin/insertbridge-host/ 2>/dev/null || true
cp /tmp/ib-vkey ~/bin/insertbridge-host/vkey2
cp "$APK" ~/bin/insertbridge-host/InsertBridge.apk

grep -q insertbridge-supervisor ~/.bashrc 2>/dev/null || cat >> ~/.bashrc <<'HOOK'

# insertbridge supervisor: keeps the Linux insert-menu daemon alive
if [ -f "$HOME/bin/insertbridge-supervisor.sh" ]; then
  (nohup bash "$HOME/bin/insertbridge-supervisor.sh" >/dev/null 2>&1 &) 2>/dev/null
fi
HOOK
cat > ~/.config/autostart/insertbridge-supervisor.desktop <<'DEOF'
[Desktop Entry]
Type=Application
Name=Insert Bridge Supervisor
Exec=/bin/bash -c 'nohup bash $HOME/bin/insertbridge-supervisor.sh >/dev/null 2>&1 &'
Hidden=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
DEOF

# 6. start everything now
(nohup bash ~/bin/insertbridge-supervisor.sh >/dev/null 2>&1 &) 2>/dev/null
sleep 3

echo ""
echo "== Done. Open a Linux app, click a text field and press the insert key"
echo "   (the key in the Caps Lock position). The Gboard insert menu opens."
echo "   Pick an emoji and it lands in the Linux app a few seconds later. =="

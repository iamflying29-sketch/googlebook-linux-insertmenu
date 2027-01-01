#!/bin/bash
# insertbridge supervisor: converges the whole insert-menu system back to healthy,
# no matter what an update wipes. Any session entry point starts it; the loop
# repairs everything else. flock prevents duplicates.
PORTFILE="/mnt/android/Documents/Sleep Guard/adb-port.txt"
STATE=/tmp/insertbridge-supervisor.log
LOCK=/tmp/insertbridge-supervisor.lock
exec 9>"$LOCK" 2>/dev/null
flock -n 9 || exit 0
HOSTDIR="$(cd "$(dirname "$0")" && pwd)/insertbridge-host"
SVC="local.insertbridge/.InsertBridgeService"

log() { echo "$(date +%T) $1" >> "$STATE"; }

repair_once() {
  [ -f "$PORTFILE" ] || return
  PORT=$(awk '{print $1}' "$PORTFILE" 2>/dev/null)
  [ -n "$PORT" ] || return
  ADB="$HOME/platform-tools/adb -s $PORT"

  # 1. host-side files (virtual keyboard, daemon, manager)
  $ADB shell 'test -f /data/local/tmp/vkey2' 2>/dev/null || {
    $ADB push "$HOSTDIR/vkey2" /data/local/tmp/vkey2 >/dev/null 2>&1 && log "vkey2 repushed"; }
  $ADB shell 'test -f /data/local/tmp/ibdaemon.sh' 2>/dev/null || {
    $ADB push "$HOSTDIR/ibdaemon.sh" /data/local/tmp/ibdaemon.sh >/dev/null 2>&1 && log "daemon script repushed"; }
  $ADB shell 'test -f /data/local/tmp/ibkill.sh' 2>/dev/null || {
    cat > /tmp/ibkill-repush.sh <<'KILL'
#!/system/bin/sh
if [ -f /data/local/tmp/ibdaemon.pid ]; then
  kill -9 $(cat /data/local/tmp/ibdaemon.pid) 2>/dev/null
  rm -f /data/local/tmp/ibdaemon.pid
fi
P="ib""daemon"
for d in /proc/[0-9]*; do
  cmd=$(tr '\0' ' ' < $d/cmdline 2>/dev/null)
  case "$cmd" in *$P*) kill -9 ${d#/proc/} 2>/dev/null;; esac
done
sleep 0.5
nohup sh /data/local/tmp/ibdaemon.sh >/dev/null 2>&1 &
sleep 1
cat /data/local/tmp/ibdaemon.pid 2>/dev/null
KILL
    $ADB push /tmp/ibkill-repush.sh /data/local/tmp/ibkill.sh >/dev/null 2>&1 && log "kill script repushed"; }

  # 2. the app itself
  if ! $ADB shell 'pm path local.insertbridge' 2>/dev/null | grep -q package; then
    if [ -f "$HOSTDIR/InsertBridge.apk" ]; then
      $ADB push "$HOSTDIR/InsertBridge.apk" /data/local/tmp/ib.apk >/dev/null 2>&1
      $ADB shell 'pm install -r /data/local/tmp/ib.apk' >/dev/null 2>&1 && log "app reinstalled"
    fi
  fi

  # 3. the accessibility service enablement
  enabled=$($ADB shell 'settings get secure enabled_accessibility_services' 2>/dev/null | tr -d '\r')
  case "$enabled" in
    *insertbridge*) ;;
    *)
      case "$enabled" in
        null|'') newv="$SVC" ;;
        *) newv="$enabled:$SVC" ;;
      esac
      $ADB shell "settings put secure enabled_accessibility_services '$newv'" 2>/dev/null
      $ADB shell 'settings put secure accessibility_enabled 1' 2>/dev/null
      log "accessibility service re-enabled"
      ;;
  esac

  # 4. the daemon process
  pid=$($ADB shell 'cat /data/local/tmp/ibdaemon.pid 2>/dev/null' 2>/dev/null | tr -d '\r')
  alive=no
  [ -n "$pid" ] && $ADB shell "test -d /proc/$pid" 2>/dev/null && alive=yes
  if [ "$alive" = no ]; then
    $ADB shell 'nohup sh /data/local/tmp/ibdaemon.sh >/dev/null 2>&1 &' 2>/dev/null
    log "daemon started"
  fi
}

while true; do
  repair_once
  sleep 30
done

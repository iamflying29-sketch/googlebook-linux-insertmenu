#!/system/bin/sh
# InsertBridge shell daemon v2
#  - on INSERTBRIDGE-HELPER-READY: inject keyevent 340 after the input connection settles
#  - on INSERTBRIDGE-COMMITTED: wait until a linuxhub window is focused, then paste via vkey
LOG=/data/local/tmp/ibdaemon.log
PIDF=/data/local/tmp/ibdaemon.pid
if [ -f $PIDF ]; then
  old=$(cat $PIDF 2>/dev/null)
  if [ -n "$old" ] && [ -d /proc/$old ]; then
    echo "$(date +%T) already running as $old, exiting" >> $LOG
    exit 0
  fi
fi
echo $$ > $PIDF
echo "$(date +%T) daemon v2 start pid=$$" >> $LOG

linux_focused() {
  dumpsys window 2>/dev/null | grep -m1 -E 'mFocusedWindow|mCurrentFocus' | grep -q linuxhub
}

logcat -c 2>/dev/null
while true; do
  logcat -v brief -s InsertBridge:I 2>/dev/null | while read -r line; do
    case "$line" in
      *INSERTBRIDGE-HELPER-READY*)
        echo "$(date +%T) helper ready, injecting after settle" >> $LOG
        sleep 0.7
        input keyevent 340
        echo "$(date +%T) keyevent 340 sent" >> $LOG
        ;;
      *INSERTBRIDGE-COMMITTED*)
        echo "$(date +%T) committed, waiting for linux focus" >> $LOG
        tries=0
        while [ $tries -lt 24 ]; do
          if linux_focused; then
            echo "$(date +%T) linux focused after $((tries)) polls, extra sync wait" >> $LOG
            sleep 1.2
            if linux_focused; then
              /data/local/tmp/vkey2 hold 2>/dev/null
              echo "$(date +%T) paste chord sent" >> $LOG
            else
              echo "$(date +%T) focus lost again, paste aborted" >> $LOG
            fi
            break
          fi
          tries=$((tries+1))
          sleep 0.25
        done
        [ $tries -ge 24 ] && echo "$(date +%T) never regained linux focus, paste dropped" >> $LOG
        ;;
    esac
  done
  echo "$(date +%T) logcat pipe ended, restarting" >> $LOG
  sleep 2
done

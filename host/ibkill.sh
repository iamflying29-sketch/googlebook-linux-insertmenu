#!/system/bin/sh
# exact daemon management: no pattern self-matches
if [ -f /data/local/tmp/ibdaemon.pid ]; then
  kill -9 $(cat /data/local/tmp/ibdaemon.pid) 2>/dev/null
  rm -f /data/local/tmp/ibdaemon.pid
fi
# sweep any orphans by scanning /proc cmdlines without the pattern in our own cmdline
P="ib""daemon"
for d in /proc/[0-9]*; do
  cmd=$(tr '\0' ' ' < $d/cmdline 2>/dev/null)
  case "$cmd" in *$P*) kill -9 ${d#/proc/} 2>/dev/null;; esac
done
sleep 0.5
nohup sh /data/local/tmp/ibdaemon.sh >/dev/null 2>&1 &
sleep 1
cat /data/local/tmp/ibdaemon.pid 2>/dev/null

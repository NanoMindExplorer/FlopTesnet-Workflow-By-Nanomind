#!/bin/bash
# watchdog.sh — keeps the FLOP voucher hunt alive unattended
# Safe to run every 10-30 min via cron (no_agent). Idempotent, no output unless it acted.
set -u
WDIR=/root/flop
ADDR="5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd"
LOG=$WDIR/state/watchdog.log
stamp(){ date '+%m%d %H:%M:%S'; }

log(){ echo "[$(stamp)] $*" >> "$LOG"; }

act=0

# 1) Kill stale node processes older than 5 min (they hog RPC connection slots and cause 429 hangs)
while IFS= read -r pid; do
  [ -z "$pid" ] && continue
  et=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
  if [ -n "$et" ] && [ "$et" -gt 300 ]; then
    kill -9 "$pid" 2>/dev/null && { log "killed stale node pid=$pid (age=${et}s)"; act=1; }
  fi
done < <(pgrep -f 'node (reconcile|md|t[0-9]|chk|chkv|q[0-9]|ev[0-9]|findch|inspect|s)\.mjs' 2>/dev/null)

# 2) Kill any session-run CLI older than 32 min (hard cap; CLI known to hang after self-refund)
while IFS= read -r pid; do
  [ -z "$pid" ] && continue
  et=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
  if [ -n "$et" ] && [ "$et" -gt 1920 ]; then
    kill -9 "$pid" 2>/dev/null && { log "killed hung session-run pid=$pid (age=${et}s)"; act=1; }
  fi
done < <(pgrep -f 'session run --via force' 2>/dev/null)

# 3) Restart hunter if it is dead but funds allow hunting
nh=$(pgrep -f '^bash /root/flop/hunter.sh' 2>/dev/null | wc -l)
if [ "$nh" -eq 0 ] 2>/dev/null; then
  free=$(timeout 45 node $WDIR/reconcile.mjs $ADDR 2>/dev/null | grep 'free_flop:' | awk '{print $2}')
  ok=$(python3 -c "print('yes' if float('${free:-0}') >= 1.5 else 'no')" 2>/dev/null || echo no)
  if [ "$ok" = "yes" ]; then
    cd $WDIR && setsid bash $WDIR/hunter.sh >> $WDIR/state/hunt-1.log 2>&1 < /dev/null &
    disown
    log "hunter dead -> relaunched detached (free=$free)"
    act=1
  else
    log "hunter dead, free=${free:-?} below reserve -> not relaunching"
  fi
fi

# 4) RPC health check: if reconcile hangs, note it (do not spam)
[ "$act" -eq 0 ] && exit 0
exit 0

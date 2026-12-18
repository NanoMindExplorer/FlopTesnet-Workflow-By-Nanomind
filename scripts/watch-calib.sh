#!/bin/bash
# watch-calib.sh — pantau sesi orphan (m14, 14b, escrow 3.0) sampai selesai, lalu ukur delta voucher.
set -u
ADDR="5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd"
WDIR=/root/flop
cd $WDIR
rec=$(ls -t $WDIR/state/receipt-hunt-*.log 2>/dev/null | head -1)
v_before=$(timeout 60 node vq2.mjs $ADDR 2>/dev/null | tail -1)
echo "$(date +%H:%M:%S) WATCH START rec=$rec voucher_before=$v_before"
for i in $(seq 1 100); do
  if [ -n "$rec" ] && grep -qE 'cooperative|TIMED_OUT|SESSION_FAILED|error' "$rec" 2>/dev/null; then
    echo "$(date +%H:%M:%S) SESSION ENDED:"; grep -E 'cooperative|TIMED_OUT|SESSION_FAILED|settle_tx' "$rec" | head -3
    sleep 20
    v_after=$(timeout 60 node vq2.mjs $ADDR 2>/dev/null | tail -1)
    echo "$(date +%H:%M:%S) voucher_after=$v_after"
    echo "=== KALIBRASI (14b): before=$v_before after=$v_after ==="
    exit 0
  fi
  sleep 30
done
echo "WATCH TIMEOUT 50 menit"

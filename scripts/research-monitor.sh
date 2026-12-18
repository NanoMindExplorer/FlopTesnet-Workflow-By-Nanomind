#!/bin/bash
# research-monitor.sh — penelitian era G_n: catat SEMUA aktivitas open/settle + delta voucher per planck.
# Output: /root/flop/state/research-Gn.csv  +  /root/flop/state/research-Gn.log
set -u
ADDR="5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd"
WDIR=/root/flop
cd $WDIR
CSV=$WDIR/state/research-Gn.csv
[ -f "$CSV" ] || echo "ts,event,detail,voucher_raw,free_raw" >> "$CSV"
last_v=""
last_seen_receipt=""
while true; do
  out=$(timeout 60 node vraw.mjs 2>/dev/null | tail -2)
  v=$(echo "$out" | grep voucher_raw | awk '{print $2}')
  f=$(echo "$out" | grep free_raw | awk '{print $2}')
  ts=$(date '+%Y-%m-%d %H:%M:%S')
  if [ -n "$v" ] && [ "$v" != "$last_v" ]; then
    if [ -n "$last_v" ]; then
      delta=$(python3 -c "
from decimal import Decimal
print(Decimal('$v')/Decimal(10**18) - Decimal('$last_v')/Decimal(10**18))" 2>/dev/null)
      # cari receipt terbaru sejak cycle lalu: settle atau timeout
      rec=$(ls -t $WDIR/state/receipt-hunt-*.log 2>/dev/null | head -1)
      outcome="?"
      model="?"; miner="?"
      if [ -n "$rec" ]; then
        grep -q '"cooperative": true' "$rec" 2>/dev/null && outcome="SETTLE" || \
        grep -q 'TIMED_OUT' "$rec" 2>/dev/null && outcome="TIMEOUT" || \
        grep -q 'SESSION_FAILED' "$rec" 2>/dev/null && outcome="FAILED" || outcome="PENDING"
        model=$(grep -oE 'model [a-z0-9/-]+' "$rec" 2>/dev/null | head -1 | cut -d' ' -f2)
        miner=$(grep -oE 'miner [0-9A-Za-z]{10}' "$rec" 2>/dev/null | head -1 | awk '{print $2}')
      fi
      echo "$ts,VOUCHER_DELTA,${outcome} model=${model} miner=${miner} delta=${delta},$v,$f" >> "$CSV"
      echo "$ts VOUCHER DELTA: $delta (voucher=$v free=$f) $outcome model=$model miner=$miner" >> $WDIR/state/research-Gn.log
    fi
    last_v="$v"
  elif [ -n "$v" ] && [ -z "$last_v" ]; then
    last_v="$v"
    echo "$ts,BASELINE,, $v,$f" >> "$CSV"
  fi
  sleep 60
done

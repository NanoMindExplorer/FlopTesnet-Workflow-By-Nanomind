#!/bin/bash
# stuck-recover.sh — AUTONOMOUS recovery of our escrow stuck in Open channels.
# Rule (user mandate 14 Dec): funds stuck >24h are recovered WITHOUT asking.
# Maintains /root/flop/state/open-channels.txt (id + first-seen timestamp, tab-separated).
set -u
W=/root/flop
F=$W/state/open-channels.txt
touch "$F"
now=$(date +%s)

# collect candidate channel ids from all receipts/logs (last 64-hex after 'channel ')
grep -rhoE 'channel 0x[0-9a-f]{64}' $W/state/*.log 2>/dev/null | awk '{print $2}' | sort -u > /tmp/cand-$$
# include ids already tracked
awk '{print $1}' "$F" >> /tmp/cand-$$
sort -u /tmp/cand-$$ | grep '^0x[0-9a-f]\{64\}$' > /tmp/cand2-$$

# query on-chain: which are still Open?
cd $W
out=$(timeout 110 node stuck-open.mjs /tmp/cand2-$$ 2>/dev/null)
open_line=$(echo "$out" | grep '^STILL_OPEN ' | sed 's/^STILL_OPEN //')
[ -z "$open_line" ] && { rm -f /tmp/cand-$$ /tmp/cand2-$$; exit 0; }

# update first-seen timestamps
new=0; recovered=0
IFS=',' read -ra arr <<< "$open_line"
for id in "${arr[@]}"; do
  id=$(echo "$id" | tr -d ' ')
  [ -z "$id" ] && continue
  if ! grep -q "^$id	" "$F"; then echo -e "$id	$now" >> "$F"; new=$((new+1)); fi
done

# recover those stuck >24h
while IFS='	' read -r id ts; do
  [ -z "$id" ] && continue
  age=$(( now - ts ))
  if [ $age -gt 86400 ]; then
    echo "[$(date '+%m%d %H:%M:%S')] RECOVER stuck channel $id (age=${age}s) tx:" >> $W/state/stuck-recover.log
    export FLOP_KEY_PASSWORD=$(cat $W/state/keystore.password)
    out=$(timeout 90 node $W/do-timeout.mjs "$id" 2>&1 | tail -1)
    echo "  $out" >> $W/state/stuck-recover.log
    if echo "$out" | grep -q '^submitted:'; then
      recovered=$((recovered+1))
      # remove from tracking (fee burned, escrow refunding)
      grep -v "^$id	" "$F" > "$F.tmp" && mv "$F.tmp" "$F"
      echo "[$(date '+%m%d %H:%M:%S')] OK escrow released: $id" >> $W/state/stuck-recover.log
    fi
    sleep 15
  fi
done < "$F"
echo "[$(date '+%m%d %H:%M:%S')] scan done: tracked-new=$new recovered=$recovered" >> $W/state/stuck-recover.log
rm -f /tmp/cand-$$ /tmp/cand2-$$

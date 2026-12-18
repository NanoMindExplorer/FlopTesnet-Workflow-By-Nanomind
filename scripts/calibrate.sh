#!/bin/bash
# calibrate.sh — SATU sesi kalibrasi aturan voucher G_n (izin user 18 Des).
# Tujuan: ukur voucher nyata per sesi berat (32b + heavy-prompt + 4096 token, escrow 1.0).
set -u
export FLOP_RPC_TIMEOUT_MS=90000
export FLOP_KEY_PASSWORD=$(cat /root/flop/state/keystore.password)
CLI="/root/flop/node_modules/.bin/flop --network testnet --rpc wss://testnet.flop.network --rpc-timeout 90000 --keystore /root/flop/keys/agent.json --password-env FLOP_KEY_PASSWORD"
ADDR="5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd"
WDIR=/root/flop
cd $WDIR
LOCKDIR=$WDIR/state/hunter.lock
if mkdir "$LOCKDIR" 2>/dev/null; then trap 'rm -rf "$LOCKDIR"' EXIT; else echo "LOCK: hunter/loop lain jalan; exit"; exit 0; fi

v_before=$(timeout 60 node vq2.mjs $ADDR 2>/dev/null | tail -1)
echo "VOUCHER BEFORE: $v_before  $(date +%H:%M:%S)"

MODEL="qwen/qwen3-32b-fp8"
pick=""
for i in 1 2 3 4 5; do
  pick=$(curl -s -m 30 "https://live.138-201-203-184.sslip.io/pick?model=$MODEL&flop=1.0")
  miner=$(echo "$pick" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('miner','-') or '-')" 2>/dev/null)
  ep=$(echo "$pick" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('endpoint','-') or '-')" 2>/dev/null)
  fee=$(echo "$pick" | python3 -c "import json,sys; print(json.load(sys.stdin).get('network_open_fee_flop_now',0))" 2>/dev/null)
  wait=$(echo "$pick" | python3 -c "import json,sys; print(json.load(sys.stdin).get('waiting',99))" 2>/dev/null)
  echo "pick try $i: miner=$miner fee=$fee waiting=$wait"
  [ "$miner" != "-" ] && [ "$wait" = "0" ] && break
  sleep 30
done
[ "${miner:-}" = "-" ] && { echo "NO MINER READY — batal tanpa biaya"; exit 1; }
echo "FEE: $fee  (kalibrasi diizinkan user walau tinggi, tapi catat)"

ch=$(openssl rand -hex 32)
probe=$(curl -s -m 30 -X POST "$ep/session/info-proof" -H 'Content-Type: application/json' -d "{\"challenge\":\"$ch\"}")
echo "$probe" | grep -q '"ready":true' || { echo "MINER NOT READY — batal tanpa biaya"; exit 1; }
echo "MINER READY: $miner @ $ep"

printf '{"action":"calibration_open","miner":"%s","endpoint":"%s","model":"%s","escrow_flop":1.0,"ts":"%s"}' \
  "$miner" "$ep" "$MODEL" "$(date +%s)" > $WDIR/state/intent-calib-$(date +%s).json

rec=$WDIR/state/receipt-calib-$(date +%s).log
timeout 2000 $CLI session run --via force --miner "$miner" --endpoint "$ep" --model $MODEL \
    --max-flop 1.0 --max-duration 2400 --max-tokens 4096 \
    --prompt "$(cat $WDIR/heavy-prompt.txt)" --json 2>&1 | tee "$rec" | grep -E 'settle_tx|cooperative|SESSION_FAILED|TIMED_OUT' | head -5

v_after=$(timeout 60 node vq2.mjs $ADDR 2>/dev/null | tail -1)
echo "VOUCHER AFTER: $v_after  $(date +%H:%M:%S)"
echo "=== KALIBRASI SELESAI: before=$v_before after=$v_after ==="

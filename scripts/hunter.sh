#!/bin/bash
# hunter.sh — autonomous FLOP voucher hunter (proven pipeline, WSS, CLI 0.12.0)
# Loop: pick fresh miner -> probe -> open escrow -> settle (=voucher) or timeout (=auto-refund, fee ~0.01)
# Stop conditions: free < MIN_FREE, no ready miner after many tries, or MAX_ROUNDS reached.
set -u
export FLOP_RPC_TIMEOUT_MS=90000
export FLOP_KEY_PASSWORD=$(cat /root/flop/state/keystore.password)
CLI="/root/flop/node_modules/.bin/flop --network testnet --rpc wss://testnet.flop.network --rpc-timeout 90000 --keystore /root/flop/keys/agent.json --password-env FLOP_KEY_PASSWORD"
ADDR="5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd"
WDIR=/root/flop
GUIDE=$WDIR/guide
mkdir -p $WDIR/cooldowns

MIN_FREE=1.50
# ESCROW ADAPTIF (strategi refill besar): escrow = 30% dari free, min 3.0, maks 50
FREE_NOW=$(timeout 45 node reconcile.mjs $ADDR 2>/dev/null | grep free_flop | awk '{print $2}')
ESCROW=$(python3 -c "
f = float('$FREE_NOW' or 0)
e = max(3.0, min(50.0, round(f*0.30, 1)))
print(e)")
echo "ESCROW ADAPTIF: free=${FREE_NOW:-?} -> escrow=${ESCROW}"
MAX_ROUNDS=30

get_free() {
  cd $WDIR
  for i in 1 2 3; do
    f=$(timeout 45 node reconcile.mjs $ADDR 2>/dev/null | grep 'free_flop:' | awk '{print $2}')
    if [ -n "$f" ]; then echo "$f"; return; fi
    sleep 20
  done
  echo ""  # still failing — caller must treat as unknown, not zero
}

cd $GUIDE
echo "=== HUNTER START $(date) ==="
for round in $(seq 1 $MAX_ROUNDS); do
  FREE=$(get_free)
  echo "--- round $round $(date +%H:%M:%S) free=${FREE:-UNKNOWN}"
  if [ -z "$FREE" ]; then echo "RPC unreachable; sleep 120 and retry"; sleep 120; continue; fi
  ok=$(python3 -c "print('yes' if float('$FREE') >= $MIN_FREE else 'no')")
  [ "$ok" = "no" ] && { echo "STOP: free below $MIN_FREE"; break; }

  # SORTIR miner: cek SEMUA model, pilih yang antriannya paling kosong (waiting=0).
  # Penelitian 13 Des: m5 (4b) waiting=6/in_progress=17 -> sesi timeout antre;
  # m17 (8b) & m6 (14b) waiting=0 -> sepi. Probes semua miner responsif ~1s.
  miner=""; ep=""; model=""
  for model_cand in qwen/qwen3-4b qwen/qwen3-8b qwen/qwen3-14b qwen/qwen3-32b-fp8; do
    pick=$(curl -s -m 30 "https://live.138-201-203-184.sslip.io/pick?model=$model_cand&flop=$ESCROW")
    parsed=$(echo "$pick" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('miner',''), d.get('endpoint',''), d.get('waiting',99), d.get('in_progress',99))" 2>/dev/null)
    [ -z "$parsed" ] && continue
    set -- $parsed; cand=$1; cand_ep=$2; waiting=$3
    [ -z "$cand" ] && continue
    [ "$waiting" != "0" ] && { echo "model $model_cand: pick=$cand waiting=$waiting (SKIP: antrian penuh)"; continue; }
    if [ -f "$WDIR/cooldowns/$cand" ]; then
      age=$(( $(date +%s) - $(cat "$WDIR/cooldowns/$cand") ))
      [ $age -lt 2700 ] && { echo "model $model_cand: $cand in cooldown (${age}s)"; continue; }
    fi
    miner=$cand; ep=$cand_ep; model=$model_cand
    echo "SORTIR: $model_cand -> $cand (waiting=0, sepi)"
    break
  done
  [ -z "$miner" ] && { echo "no miner with empty queue after sorting all models; sleep 120"; sleep 120; continue; }

  # FEE GUARD: jangan buka saat fee multiplier tinggi (dana jangan terbuang)
  fee_now=$(echo "$pick" | python3 -c "import json,sys; print(json.load(sys.stdin).get('network_open_fee_flop_now',0))" 2>/dev/null)
  expensive=$(python3 -c "print('yes' if float('$fee_now' or 0) > 1.35 else 'no')" 2>/dev/null)
  [ "$expensive" = "yes" ] && { echo "FEE GUARD: open fee ${fee_now} > 1.35 (congestion); sleep 300"; sleep 300; continue; }
  echo "fee ok: ${fee_now} FLOP/open"

  # ANTI-BOROS 2: anggaran fee harian — jika total fee yang dibakar hari ini > 6 FLOP, stop sampai besok
  today=$(date +%F)
  cat $WDIR/state/fee-*.log 2>/dev/null | grep "^$today " | awk '{s+=$2} END {print s+0}' > /tmp/feesum
  feesum=$(cat /tmp/feesum 2>/dev/null || echo 0)
  over=$(python3 -c "print('yes' if float('$feesum' or 0) > 6.0 else 'no')" 2>/dev/null)
  [ "$over" = "yes" ] && { echo "FEE BUDGET: total fee hari ini ${feesum} > 6 FLOP; stop antar-jaga sampai besok"; break; }
  echo "$today $fee_now open $miner" >> $WDIR/state/fee-$(date +%Y%m).log
  cfile=$WDIR/cooldowns/$miner
  if [ -f "$cfile" ]; then
    last=$(cat "$cfile"); now=$(date +%s)
    age=$(( now - last ))
    if [ $age -lt 2700 ]; then echo "miner $miner in cooldown ${age}s; sleep 90"; sleep 90; continue; fi
  fi

  # probe (challenge 64 hex, need ready:true + genesis match)
  ch=$(openssl rand -hex 32)
  probe=$(curl -s -m 30 -X POST "$ep/session/info-proof" -H 'Content-Type: application/json' -d "{\"challenge\":\"$ch\"}")
  echo "$probe" | grep -q '"ready":true' || { echo "miner not ready; sleep 60"; sleep 60; continue; }
  echo "$probe" | grep -q '918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800' || { echo "genesis mismatch; sleep 60"; sleep 60; continue; }
  echo "miner $miner @ $ep READY"

  # intent file BEFORE open (SOP)
  printf '{"action":"session_open","miner":"%s","endpoint":"%s","model":"%s","escrow_flop":%s,"ts":"%s"}' \
    "$miner" "$ep" "$model" "$ESCROW" "$(date +%s)" > $WDIR/state/intent-hunt-$(date +%s).json

  rec=$WDIR/state/receipt-hunt-$(date +%s).log
  timeout 1800 $CLI session run --via force --miner "$miner" --endpoint "$ep" --model $model \
      --max-flop $ESCROW --max-duration 1200 --max-tokens 128 \
      --prompt "Reply with the word OK and nothing else." --json 2>&1 | tee "$rec" | grep -E 'settle_tx|cooperative|SESSION_FAILED|TIMED_OUT' | head -5

  if grep -q '"cooperative": true' "$rec"; then
    echo "VOUCHER_SETTLED round=$round miner=$miner"
  else
    echo "round failed; miner cooldown 45m"
    date +%s > "$cfile"
  fi
  sleep 90
done
echo "=== HUNTER END $(date) ==="

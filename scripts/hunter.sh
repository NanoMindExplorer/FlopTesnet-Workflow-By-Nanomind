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

# SINGLE-FLIGHT LOCK: cegah dua hunter jalan bersamaan (penyebab laporan/aksi ganda)
LOCKDIR=$WDIR/state/hunter.lock
lock_take() {
  if mkdir "$LOCKDIR" 2>/dev/null; then echo $$ > "$LOCKDIR/pid"; return 0; fi
  lp=$(cat "$LOCKDIR/pid" 2>/dev/null || echo "")
  if [ -n "$lp" ] && ! kill -0 "$lp" 2>/dev/null; then rm -rf "$LOCKDIR"; mkdir "$LOCKDIR" 2>/dev/null && { echo $$ > "$LOCKDIR/pid"; return 0; }; fi
  return 1
}
if lock_take; then
  trap '[ "$(cat $LOCKDIR/pid 2>/dev/null)" = "$$" ] && rm -rf "$LOCKDIR"' EXIT
else
  echo "LOCK: hunter sudah berjalan (pid $(cat $LOCKDIR/pid 2>/dev/null)); exit"
  exit 0
fi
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
  for model_cand in qwen/qwen3-32b-fp8 qwen/qwen3-14b qwen/qwen3-8b qwen/qwen3-4b; do
    pick=$(curl -s -m 30 "https://live.138-201-203-184.sslip.io/pick?model=$model_cand&flop=$ESCROW")
    parsed=$(echo "$pick" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('miner','-') or '-', d.get('endpoint','-') or '-', d.get('waiting',99), d.get('in_progress',99), d.get('min_escrow_flop',0))" 2>/dev/null)
    [ -z "$parsed" ] && continue
    read -r cand cand_ep waiting in_progress min_esc _rest <<EOF
$parsed
EOF
    [ -z "$cand" ] && continue
    [ "$(python3 -c "print('no' if float('$ESCROW' or 0)+0.01 >= float('$min_esc' or 0) else 'yes')" 2>/dev/null)" = "yes" ] && { echo "model $model_cand: min_escrow=$min_esc > escrow=$ESCROW (SKIP: escrow kurang)"; continue; }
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

  # FEE GUARD v3 (mandat user 17 Des malam): ABSOLUT max 1.0 FLOP per open + strategi
  # frekuensi-adaptif: open sering selama fee <= 1.0 dan sesi menghasilkan voucher.
  fee_now=$(echo "$pick" | python3 -c "import json,sys; print(json.load(sys.stdin).get('network_open_fee_flop_now',0))" 2>/dev/null)
  expensive=$(python3 -c "print('yes' if float('$fee_now' or 0) > 1.0 else 'no')" 2>/dev/null)
  [ "$expensive" = "yes" ] && { echo "FEE GUARD: fee ${fee_now} (>1.0 FLOP absolut); sleep 300"; sleep 300; continue; }
  echo "fee ok: ${fee_now} FLOP/open (<=1.0)"

  # EV GUARD v4 (mandat user 17 Des malam: FREKUENSI, fee absolut <=1.0):
  # (1) voucher dari G_n per token katalog x 2e-8 (terverifikasi on-chain);
  # (2) refill = max(10, 2x gross settle), cap 100/24 jam.
  # Settle membayar escrow ke miner; timeout refund escrow (hilang fee saja).
  # ESCROW adaptif-frekuensi: min(5.0, free - fee - 1.5) — PAGAR WALLET 1.5 (mandat user
  # 22:05: saldo wallet tidak boleh kurang 1,5) tetap berlaku; frekuensi dari fee murah + escrow kecil 0.8.
  FREE_NOW=$(get_free)
  room=$(python3 -c "print(max(0, round(float('$FREE_NOW' or 0) - float('$fee_now' or 0) - 1.5, 1)))" 2>/dev/null)
  ESCROW=$(python3 -c "
room = float('$room' or 0)
e = min(5.0, room) if room >= 0.8 else 0.0
print(round(e, 1))" 2>/dev/null)
  [ "$(python3 -c "print('yes' if float('$ESCROW' or 0) < 0.8 else 'no')" 2>/dev/null)" = "yes" ] && { echo "ROOM GUARD: free ${FREE_NOW} terlalu tipis utk escrow 0.8 + fee; sleep 120"; sleep 120; continue; }
  est_v=$(python3 -c "print(round(0.020*0.524, 4))" 2>/dev/null)
  echo "ESCROW Gx-GUARD: fee=${fee_now} room=${room} -> escrow=${ESCROW} (est voucher/sesi ≈ ${est_v} @ 32b+4096tok)"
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

  # PROMPT EVOLUSI (18 Des v2, mandat user): generator unik per open.
  # Kombinasi acak domain x aspek x tugas x kendala x tema + parameter numerik acak.
  # Riwayat hash persisten (state/prompt-history.jsonl): tabrakan -> regenerasi.
  # Gerbang kualitas: panjang, jumlah bab, rasio kalimat unik, kepadatan digit.
  # Gagal gerbang -> MENUNGGU (exit 2 -> sleep 300), bukan open dengan prompt jelek.
  # Densitas bab naik otomatis seiring riwayat (evolusi kepadatan detail).
  evout=$(timeout 120 python3 $WDIR/prompt-evolver.py 2>&1)
  pfile=$(echo "$evout" | tail -1)
  if [ ! -f "$pfile" ]; then
    echo "PROMPT EVOLUSI: $evout | sleep 300 (menunggu, per mandat)"
    echo "$(date +%s)|EVOLUSI_GAGAL|0|-" >> $WDIR/state/prompt-variant.log
    sleep 300; continue
  fi
  vname=$(basename "$pfile")
  echo "PROMPT VARIANT: $vname"
  echo "$(date +%s)|$vname|$ESCROW|$miner" >> $WDIR/state/prompt-variant.log

  # intent file BEFORE open (SOP)
  printf '{"action":"session_open","miner":"%s","endpoint":"%s","model":"%s","escrow_flop":%s,"prompt_variant":"%s","ts":"%s"}' \
    "$miner" "$ep" "$model" "$ESCROW" "$(basename $pfile)" "$(date +%s)" > $WDIR/state/intent-hunt-$(date +%s).json

  rec=$WDIR/state/receipt-hunt-$(date +%s).log
  timeout 1800 $CLI session run --via force --miner "$miner" --endpoint "$ep" --model $model \
      --max-flop $ESCROW --max-duration 2400 --max-tokens 4096 \
      --prompt "$(cat $pfile)" --json 2>&1 | tee "$rec" | grep -E 'settle_tx|cooperative|SESSION_FAILED|TIMED_OUT' | head -5

  if grep -q '"cooperative": true' "$rec"; then
    echo "VOUCHER_SETTLED round=$round miner=$miner"
    echo 0 > $WDIR/state/consec-fails; rm -f $WDIR/state/fee-cap-low
  else
    echo "round failed; miner cooldown 45m"
    date +%s > "$cfile"
    # CIRCUIT BREAKER: 3 gagal berturut-turut -> jeda panjang + turunkan batas fee ke 60x
    # sampai ada settle sukses (pelajaran 17 Des malam: 11 open, 11 gagal, 0 settle saat congestion)
    cf=$(( $(cat $WDIR/state/consec-fails 2>/dev/null || echo 0) + 1 ))
    echo $cf > $WDIR/state/consec-fails
    echo "consec-fails=$cf"
    if [ "$cf" -ge 3 ]; then
      echo 1 > $WDIR/state/fee-cap-low
      echo "CIRCUIT BREAKER: $cf gagal berturut-turut; batas fee turun sementara ke 60x + jeda 1800s"
      sleep 1800
    fi
  fi
  # FREKUENSI ADAPTIF (riset 17 Des malam): Gn-per-fee maksimal.
  # - Voucher/fee naik 7x di model besar (32b 0.0106 vs 4b 0.0014 per fee 0.64) -> model besar prioritas
  #   selama escrow cukup; kalau escrow kecil, hunter otomatis turun tier (skip min_escrow).
  # - Fee murah (<=0.3) = jendela emas: nyaris tanpa jeda antar open. Fee 0.3-1.0: jeda 60s.
  if python3 -c "import sys; sys.exit(0 if float('$fee_now' or 1) <= 0.3 else 1)" 2>/dev/null; then sleep 10; else sleep 60; fi
done
echo "=== HUNTER END $(date) ==="

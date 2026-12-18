#!/bin/bash
# deepseek-watch.sh — pantau ketersediaan DeepSeek V4.1 Flash (763B) di jaringan testnet.
# Loop cek tiap 15 menit: (1) /pick untuk model deepseek, (2) registry model on-chain.
# Keluar (exit) begitu DeepSeek tersedia -> notifikasi otomatis terkirim.
LOG=/root/flop/state/deepseek-watch.log
echo "$(date '+%F %H:%M') watcher START" >> $LOG
while true; do
  ts=$(date '+%F %H:%M')
  # 1) pick endpoint (miner serving check)
  pick=$(curl -s -m 20 'https://live.138-201-203-184.sslip.io/pick?model=deepseek-ai/DeepSeek-V4.1-Flash-1017&flop=5' 2>/dev/null)
  if echo "$pick" | grep -q '"miner"'; then
    miner=$(echo "$pick" | python3 -c "import json,sys; print(json.load(sys.stdin).get('miner',''))" 2>/dev/null)
    echo "$ts *** DEEPSEEK SERVED! miner=$miner" >> $LOG
    echo "$ts DEEPSEEK AVAILABLE miner=$miner" > /root/flop/state/DEEPSEEK-READY.flag
    exit 0
  fi
  # 2) registry on-chain (model terdaftar?)
  reg=$(cd /root/flop && timeout 60 ./node_modules/.bin/flop --network testnet --rpc wss://testnet.flop.network --rpc-timeout 90000 model list --json 2>/dev/null | python3 -c "
import json,sys
try:
  d=json.load(sys.stdin)
  ds=[m for m in d.get('models',[]) if 'DeepSeek' in m.get('name','')]
  print('registry:', len(ds), 'models:', [m['name'] for m in ds])
except: print('registry: query failed')" 2>/dev/null)
  echo "$ts $reg (pick: not served)" >> $LOG
  sleep 900
done

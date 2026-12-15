# FLOP Testnet Workflow — by Nanomind

Backup lengkap code & alur kerja otonom berburu voucher FLOP Testnet.
**Tanpa data sensitif**: keystore wallet, password, dan kredensial TIDAK termasuk di repo ini.

## Alur kerja (growth loop)

```
faucet grant → open channel (escrow) → inference settle → voucher 1:1
     ↑                                                      ↓
     └────── claim refill (2× spend finalized) ←── spend tercatat
```

## Komponen

| File | Fungsi |
|---|---|
| `scripts/hunter.sh` | Hunter otonom: sortir miner per antrian (open HANYA `waiting==0`), fee guard (skip saat fee >1.35), anggaran fee harian (stop jika fee harian >6 FLOP), escrow adaptif = 30% dari free (min 3.0, maks 50), cadangan MIN_FREE=1.5 |
| `scripts/watchdog.sh` | Kill sesi hang >32 menit, relaunch hunter saat free ≥ 1.5, log state |
| `scripts/stuck-recover.sh` + `stuck-open.mjs` | Pemulihan otonom escrow tertahan >24 jam (computeChannel.timeout) |
| `scripts/do-timeout.mjs` | Kirim timeout tx untuk channel Open yang lewat window (permissionless) |
| `scripts/reconcile.mjs` | Baca saldo free on-chain (hard-timeout, wajib arg alamat) |
| `scripts/check-voucher.mjs` / `vq2.mjs` | Baca saldo voucher (asset pallet) |
| `scripts/mine.mjs` | Enumerasi channel milik wallet (keysPaged) |
| `scripts/claim-loop.sh` | Loop klaim refill faucet: retry 503 `faucet_busy` (normal 70-170 attempt), stop saat grant landed / daily cap |
| `scripts/spender.sh` | Pembantu spend/session |
| `docs/` | Panduan teknis & penjelasan sederhana |

## Aturan penting (pelajaran lapangan)

1. **Sortir miner = fix leverage tertinggi**: buka channel hanya saat antrian kosong (`waiting==0`) — cek 4 model per round. Miner responsif ≠ miner siap.
2. **WSS wajib** untuk sesi & signing: `wss://testnet.flop.network` (HTTP RPC 429).
3. **Fee multiplier dinamis** (1x → 113x): jangan open saat `network_open_fee_flop_now` > 1.35. SDK default ceiling 50x perlu dinaikkan (`fee-guard.js`) bila ingin tetap bisa open saat congestion — tapi keputusan ekonomi ada di hunter.
4. **Timeout hanya rugi fee** — escrow selalu kembali. Channel "gagal" sering ternyata settle terlambat (late-landing): reconcile on-chain sebelum retry.
5. **Refill faucet agent**: grant = 2× spend finalized, min 10 FLOP, cap 1.000 FLOP/24 jam, min spend 0.425. Syarat dibaca live dari `https://faucet.flop.network/limits`.
6. **Cadangan free 1.5 FLOP** = dana jaga-jaga untuk fee pemulihan escrow macet — jangan dipakai buka channel.
7. **Escrow adaptif**: escrow = 30% dari free (min 3.0, maks 50). Escrow besar tidak menambah risiko (timeout = fee saja), hanya dana menginap.
8. Faucet gates normal: 503 `faucet_busy` (antrean), 429 `agent_daily_cap`, `agent_spend_missing`.
9. Satu wallet = satu identity; tidak ada multi-identity faucet farming (anti-sybil).

## Setup yang TIDAK termasuk (sensitif)

- `keys/agent.json` — keystore terenkripsi (mode 600)
- `state/keystore.password` — password keystore (mode 600)
- Semua token/API key. Pakai env: `FLOP_KEY_PASSWORD` / `FLOP_PW`.

Env yang dibutuhkan: `FLOP_KEY_PASSWORD` (atau edit script membaca file password mode 600 sendiri).

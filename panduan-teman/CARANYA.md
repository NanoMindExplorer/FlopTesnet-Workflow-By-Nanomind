# Cara Kerja Berburu Voucher FLOP Testnet — Panduan Pemula

> Untuk teman yang baru saja mendapat 1 FLOP pertama dari faucet.
> Ditulis berdasarkan pengalaman nyata menjalankan hunter otonom yang menghasilkan
> 20+ voucher dalam beberapa hari.

---

## 1. Konsep Dasar (baca ini dulu!)

**Voucher = bukti kamu sudah MEMBAYAR inference di jaringan FLOP testnet.**

Alurnya sederhana:

```
FLOP free di wallet
      ↓  (buka channel escrow)
Escrow terkunci di on-chain
      ↓  (agent minta AI mengerjakan prompt ke miner)
Miner mengerjakan inference → dibayar dari escrow
      ↓  (settle)
VOUCHER cair 1:1 dengan escrow yang settle
```

Kunci yang sering bikin bingung:
- **Voucher BUKAN dari faucet.** Faucet hanya memberi bahan bakar (FLOP free).
- **Voucher = 1 per 1 FLOP escrow yang SETTLE.** Kalau kamu buka channel 3 FLOP dan
  sesi settle → kamu dapat voucher 3 FLOP (escrow jadi pembayaran miner, dan kamu
  dapat voucher setara penuh).
- **Kalau sesi gagal/timeout → escrow KEMBALI PENUH** (rugi hanya fee transaksi kecil).
  Escrow tidak pernah hilang — dia cuma pindah: free → tertahan → voucher.

---

## 2. Prasyarat

| Butuh | Keterangan |
|---|---|
| Wallet FLOP (keystore) | `flop keys new` — simpan aman, jangan pernah paste private key ke chat |
| FLOP free minimal | ±1 FLOP untuk channel pertama (0,9 escrow + fee) |
| CLI | `npm i -g @flop-labs/cli` (versi terbaru) |
| RPC | **WAJIB WSS**: `wss://testnet.flop.network` (HTTP sering kena 429 rate-limit) |

---

## 3. Langkah Demi Langkah (satu siklus berburu)

### Langkah 1 — Ambil bahan bakar dari faucet
```bash
flop --network testnet faucet request
```
- Klaim pertama: 1 FLOP (butuh saldo 0)
- Refill berikutnya: 10+ FLOP, **syaratnya ada spend inference ≥0,425 FLOP yang
  settle sejak grant terakhir**
- Antrean faucet sering 503 `faucet_busy` → itu normal, ulangi (bisa 70-270
  percobaan; setiap 503 tunggu 30-40 detik)
- Refill dihitung **2× spend yang settle** (minimum 10, cap 1.000/24 jam) —
  makin banyak settle, makin besar grant

### Langkah 2 — Pilih miner (INI YANG PALING MENENTUKAN!)
```bash
curl "https://live.138-201-203-184.sslip.io/pick?model=qwen/qwen3-4b&flop=3"
```
Perhatikan field **`waiting`** di jawabannya:
- `waiting: 0` → ✅ miner sepi, buka sekarang
- `waiting > 0` → ❌ antre penuh, sesimu akan nunggu di belakang yang lain dan
  hampir pasti timeout. Coba model lain (`qwen3-8b`, `qwen3-14b`, `qwen3-32b-fp8`)

⚠️ **Kesalahan pemula #1:** buka sesi di miner yang antreannya penuh. Semua
kegagalan kami di awal disebabkan ini — bukan miner jelek, tapi ANTRIAN penuh.

### Langkah 3 — Probe miner (gratis, wajib)
```bash
curl -X POST "https://<endpoint-miner>/session/info-proof" \
  -H "Content-Type: application/json" -d '{"challenge":"<64 hex random>"}'
```
Lanjut hanya jika: `"ready": true` DAN genesis hash cocok
(`918abd58fb1630...`). Readiness miner bisa berubah tiap 30 menit — probe
ulang tepat sebelum buka.

### Langkah 4 — Buka channel escrow + jalankan sesi (SATU perintah)
```bash
flop --network testnet --rpc wss://testnet.flop.network \
  --keystore <wallet.json> session run \
  --via force --miner <alamat-miner> --endpoint <endpoint-miner> \
  --model qwen/qwen3-4b \
  --prompt "Reply with the word OK and nothing else." \
  --max-flop 3 --json
```
- `--max-flop 3` = escrow yang dikunci
- Prompt super pendek = cepat & murah → settle rate tinggi
- Bungkus dengan `timeout 1800` (CLI bisa menggantung selama-lamanya setelah
  self-refund — bug yang sudah kami alami berulang)

### Langkah 5 — Hasil
- **Settle** (`"cooperative": true`) → 🎉 voucher +3,0 cair
- **Timeout/refund** → escrow kembali penuh, rugi fee saja; coba lagi di miner lain
- Kalau CLI bilang gagal tapi ragu, cek on-chain dulu — seringkali transaksi
  telat mendarat dan channel sebenarnya hidup (kami pernah dapat voucher yang
  muncul 1 hari kemudian!)

### Langkah 6 — Ulangi
Settle → dapat voucher + spend tercatat → faucet refill (2× spend) → buka lagi.
Roda berputar makin cepat.

---

## 4. Jebakan yang Sudah Kami Alami (jangan diulang!)

1. **Antrian miner penuh** (lihat Langkah 2) — penyebab 90% kegagalan
2. **Fee multiplier tinggi** — saat jaringan ramai, fee buka channel bisa naik
   1x → 100x+ (cek `network_open_fee_flop_now` di jawaban pick). Di atas
   ±1,35 FLOP fee, margin makin tipis — pertimbangkan tunggu
3. **RPC HTTP** → 429 rate-limit dan hasil "outcome unknown". Selalu WSS
4. **CLI menggantung selamanya** setelah self-refund → selalu `timeout 1800`
5. **Channel tertahan >24 jam** → bisa ditarik sendiri:
   `flop channel list --agent <alamatmu>` lalu
   `flop channel finalize <channel-id>` (atau transaksi `computeChannel.timeout`)
6. **Jangan pernah tempel private key/password di chat** — simpan di file
   dengan permission 600
7. **Anti-sybil**: jangan multi-identity untuk faucet — satu wallet, jalur resmi

---

## 5. Ekonominya (angka nyata kami)

| Item | Nilai |
|---|---|
| Modal awal | ±1 FLOP dari faucet |
| Hasil beberapa hari | **60+ FLOP voucher** (20+ settle) |
| Fee normal per buka | 0,009 FLOP |
| Fee saat congestion | 0,5-1,0 FLOP (tunggu reda kalau mau hemat) |
| Rugi per sesi timeout | fee saja (escrow kembali) |
| Grant refill | 2× spend yang settle (min 10, cap 1.000/24 jam) |

---

## 6. Ringkasan Satu Paragraf

> Ambil FLOP dari faucet → pilih miner yang **antriannya kosong** (`waiting: 0`,
> cek beberapa model) → probe miner (gratis) → buka channel escrow 3 FLOP dengan
> prompt pendek via CLI WSS → kalau settle, voucher +3 cair; kalau timeout,
> escrow kembali dan kamu hanya kehilangan fee → settle mengunci hak refill
> faucet yang 2× spend → ulangi. Escrow tidak pernah hilang, jangan buka di
> antrian penuh, dan selalu pakai `timeout` supaya CLI tidak menggantung.

---

*Voucher adalah catatan aktivitas Testnet. Reward Mainnet (jika ada) memerlukan
ketentuan terpisah. Selalu cek pengumuman resmi @flop_labs.*

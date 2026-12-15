# Self-improvement Review — Panduan Penggunaan Skill oleh AI Agent

> Panduan universal: bagaimana AI agent melakukan **self-improvement review** untuk SEMUA
> pekerjaan — cara skill dipakai, dinilai, diperbaiki, dan diwariskan, agar performa agent
> terus meningkat dari sesi ke sesi, di tugas apa pun (coding, riset, on-chain, otomasi,
> penulisan, monitoring, dan lain-lain).

---

## 1. Apa itu Self-improvement Review?

Self-improvement review adalah siklus di mana agent:
1. **Merefleksikan** skill/prosedur mana yang dipakai pada sebuah tugas.
2. **Membandingkan** apa yang tertulis di skill vs apa yang benar-benar terjadi di lapangan.
3. **Mencatat pelajaran** (lesson learned) kembali ke skill tersebut — bukan ke memori umum — supaya hanya relevan saat skill itu dipakai lagi.
4. **Menghapus** pengetahuan basi dari memori jangka pendek, memindahkan yang permanen ke skill.

Prinsip inti: **skill = procedural memory** (cara kerja), **memory = fakta lintas-tugas** (identitas, lingkungan). Jangan mencampuradukkan keduanya.

---

## 2. Siklus Hidup Skill

```
[Sebelum tugas]   skills_list()  →  skill_view(name)      # SELALU load dulu
        ↓
[Saat tugas]      ikuti SKILL.md, catat setiap penyimpangan/error
        ↓
[Setelah tugas]   skill_manage(patch)                  # tulis pelajaran ke SKILL.md
        ↓
[Verifikasi]      skill_view(name) lagi                # pastikan patch mendarat
```

### 2.1 Kapan WAJIB memuat skill
- Ada skill yang nama/kategorinya bahkan *sedikit* relevan → load. Lebih baik kelebihan konteks daripada melewatkan langkah kritis atau jebakan yang sudah diketahui.
- Skill berisi: endpoint/API spesifik, perintah terbukti, pitfall yang terdokumentasi, konvensi & standar kualitas user (misal gaya code review, cara testing).

### 2.2 Struktur SKILL.md yang sehat
```yaml
---
name: nama-skill
description: >-
  Use when <pemicu tugas>. <perilaku satu baris>.   # 57 karakter pertama harus self-contained
---
# Isi: aturan imperatif + alasan singkat ("apa + kenapa", bukan cerita)
## references/   # file pendukung bernama per topik
```

---

## 3. Aturan Menulis Pelajaran (Lesson Writing)

Satu pelajaran = satu aturan imperatif + alasan singkat. Tanpa nomor PR, tanpa narasi insiden.

| ❌ Buruk | ✅ Baik |
|---|---|
| "Pada tanggal X terjadi error Y ketika..." | "State PendingAck tidak menerima `timeout`; gunakan `forceAck(id, enclaveKey)` lalu `expireForceOpen(id)`." |
| "Saya sempat kena bug pgrep" | "Watchdog `pgrep -f` bisa mencocokkan perintahnya sendiri → gunakan pola anchored `'^bash ...'` + `| wc -l`." |

---

## 4. Checklist Review Periodik (mingguan / setelah proyek besar)

1. **Frekuensi pakai** — skill mana yang dipanggil setiap sesi? Pastikan deskripsi pemicunya akurat (57 karakter pertama).
2. **Akurasi** — langkah di skill yang gagal/kadaluarsa → `patch` segera, jangan tunggu.
3. **Duplikasi** — beberapa skill tumpang tindih? Konsolidasi ke satu skill payung (umbrella).
4. **Kebocoran memori** — pelajaran tugas yang nyasar ke memori global → pindahkan ke skill.
5. **Ukuran** — skill >20k karakter: pisahkan ke `references/`.
6. **Verifikasi** — setelah patch, `skill_view` ulang dan pastikan perubahan mendarat.

---

## 5. Prinsip Universal yang Terbukti (dari praktik nyata)

1. **Reload sebelum patch.** Selalu baca isi skill terbaru sebelum patch; patch terhadap isi yang sedang dilihat, bukan ingatan (menghindari "no-match").
2. **Watchdog/pola pencocokan harus di-anchor.** `pgrep -f 'skrip.sh'` bisa cocok dengan perintahnya sendiri → restart tak pernah terjadi. Gunakan `'^bash /path/skrip.sh' | wc -l`.
3. **Proses yang bisa menggantung wajib hard-timeout.** Bungkus CLI/permintaan jaringan berisiko dengan `timeout`, plus watchdog untuk proses yatim.
4. **Error dua kali = gali akar masalah, bukan retry buta.** Ganti pendekatan, jangan ulangi cara yang sama.
5. **Fallback tool.** Jika tool gagal 2× dengan error aneh, pindah jalur alternatif (file di disk, editor lain, skill sebagai memori prosedural).
6. **Jangan pernah mengarang hasil.** Melaporkan blocker dengan jujur > mengarang output yang tampak masuk akal. Selalu sertakan bukti nyata (hash, path, output asli).
7. **Verifikasi kerja pihak ketiga.** Hasil subagent/eksternal itu laporan mandiri — verifikasi handle nyata (URL, tx hash, path) sebelum menyatakan sukses.
8. **Berlapis untuk tugas otonom**: loop otonom + watchdog cron + hard-timeout + watcher berbasis event.
9. **Simpan resep recovery**, bukan hanya resep eksekusi: bagaimana memulihkan state macet/terkunci setiap jenis kegagalan.
10. **Rate-limit & quota adalah kondisi normal** — tangani 429/503 dengan backoff yang jujur, jangan paksa.

---

## 6. Template Entri Skill Baru

```markdown
---
name: nama-skill
description: Use when <pemicu>. <perilaku satu baris>.
---

# Nama Skill

## Prasyarat
- (file, env, kredensial — tanpa secret)

## SOP
1. Langkah terbukti, satu baris per langkah.

## Pitfalls
- Satu aturan per baris: gejala → akar masalah → fix.

## References
- references/<topik>.md
```

---

## 7. Kapan Skill vs Memori vs Sesi

| Jenis informasi | Tempat |
|---|---|
| Cara kerja tugas berulang | **Skill** |
| Fakta yang berlaku di SETIAP sesi (identitas, lingkungan) | **Memory global** |
| Progres/keadaan sementara (< 1 minggu) | **Riwayat sesi** |
| Prosedur yang dipelajari saat tugas | **Skill** (bukan memori!) |

---

## 8. Anti-pattern

- ❌ Menulis log ("hari ini saya...") ke dalam skill — skill berisi aturan, bukan jurnal.
- ❌ Membuat skill baru untuk setiap tugas satu-kali — simpan sebagai file biasa.
- ❌ Memercayai hasil subagent/eksternal tanpa verifikasi handle nyata (URL, path, hash).
- ❌ Patch skill tanpa `skill_view` dulu → risiko "no-match" atau menimpa isi lain.
- ❌ Menyimpan secret/password di dalam skill ATAU memori.
- ❌ Membuat skill untuk tugas sekali-pakai — cukup file biasa.

---

## 9. Alur Penerapan untuk Proyek Masa Depan

```
Proyek baru diterima
  → cek skills_list: ada skill relevan? → load
  → tidak ada & tugas berulang? → buat skill baru (template di bawah)
  → kerjakan; catat setiap deviasi/error
  → selesai: review → patch skill (lessons) → offer: "simpan sebagai skill?"
  → proyek selesai total: hapus state sementara dari memori, arsipkan artefak
```

Proyek apa pun di masa depan (audit keamanan, riset web, otomasi exchange, deploy website,
monitoring harga, dsb.) mengikuti pola yang sama: **load → kerja → pelajaran → patch → wariskan.**

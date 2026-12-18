#!/usr/bin/env python3
"""prompt-evolver.py — generator prompt unik per open (evolusi berkelanjutan).

- Setiap open: kombinasi acak domain x aspek x jenis tugas x kendala x tema + parameter numerik acak
- Riwayat persisten (state/prompt-history.jsonl) dengan sha256; tabrakan -> regenerasi
- Gerbang kualitas: panjang, jumlah bab, rasio kalimat unik, kepadatan detail (angka/tabel/rujukan bagian)
- Gagal gerbang terus -> exit 2 (hunter menunggu, BUKAN open dengan prompt jelek)
- --test N: bukti uniqueness N prompt + metrik kualitas, TANPA menyentuh hunter (dry-run)
- Densitas detail naik otomatis seiring jumlah prompt yang sudah dipakai (era learning)
"""
import hashlib, json, os, random, sys, time

W = "/root/flop"
HIST = f"{W}/state/prompt-history.jsonl"
OUTDIR = f"{W}/state/prompts-gen"
os.makedirs(OUTDIR, exist_ok=True)

DOMAINS = [
    ("teori bilangan", "faktorisasi, kongruensi, fungsi Euler, CRT, bilangan prima"),
    ("kombinatorika", "prinsip inklusi-eksklusi, bijeksi, fungsi pembangkit, rekurensi"),
    ("aljabar linear", "dekomposisi matriks, nilai singular, determinan, ruang eigen"),
    ("fisika relativistik", "gerak hiperbolik, dilatasi waktu, doppler relatif, rapidity"),
    ("kriptografi", "sandi klasik, hash, tanda tangan, protokol autentikasi"),
    ("teori antrian", "proses Poisson, M/M/c, utilisasi, distribusi waktu tunggu"),
    ("teori graf", "aliran maksimum, pencocokan, pewarnaan, graf planar"),
    ("metode numerik", "akar persamaan, integrasi numerik, stabilitas, orde konvergensi"),
    ("teori pembelajaran mesin", "backpropagation, gradien, regularisasi, konvergensi optimizer"),
    ("teori kompilasi", "parsing, alokasi register, analisis dataflow, reduksi tak-terputusan"),
    ("ekonomi komputasi", "lelang kapasitas, strategi penawaran, elastisitas harga, kapasitas G_n"),
    ("geometri diskrit", "titik lattice, poligon konveks, packing, jarak antar himpunan"),
]
ASPECTS = [
    ("pembuktian keminimalan", "daftar kandidat yang ditolak satu per satu dengan alasan modular"),
    ("implementasi multi-metode", "tiga pendekatan algoritmik berbeda pada soal yang sama dibandingkan penuh"),
    ("perhitungan presisi tinggi", "12 digit signifikan dibawa melalui setiap langkah antara"),
    ("analisis kompleksitas", "O-notation dengan penjelasan mengapa bound-nya ketat"),
    ("verifikasi silang", "jawaban diverifikasi ulang dengan metode independen yang berbeda total"),
    ("kasus tepi dan batas", "semua nilai batas, degenerasi, dan degenerate input diperiksa"),
    ("reduksi dan keputusan", "reduksi dari masalah yang diketahui sulit dengan konstruksi lengkap"),
    ("simulasi analitik", "seribu kejadian dihitung analitik (tanpa kode) dan ditabulasikan"),
]
TASKS = [
    "temukan jawaban eksak lalu buktikan optimalnya secara exhaustif",
    "turunkan rumus tertutup lalu uji dengan tiga kasus numerik berbeda",
    "bandingkan tiga algoritma pada instans yang sama dan rangking dengan tabel",
    "buktikan pernyataan berikut, lalu tunjukkan penyangkalnya jika satu syarat dilepas",
    "hitung nilai eksak dan berikan interval kepercayaan metodenya",
    "rancang algoritma, buktikan benar, lalu analisis batas bawah kompleksitasnya",
]
CONSTRAINTS = [
    "semua tabel ditampilkan penuh tanpa elipsis",
    "setiap langkah antara ditampilkan, dilarang menulis 'dan seterusnya'",
    "jawaban berformat laporan teknis: pendekatan, perhitungan, tabel, ringkasan",
    "angka antara dibawa 12 digit signifikan sampai jawaban akhir",
    "setiap klaim disertai satu baris justifikasi kuantitatif",
    "tabel dibangun kolom-per-kolom dengan nilai yang dihitung, bukan ilustrasi",
]
THEMES = [
    ("menara Babel komputasi", "kerangka metafora menara: setiap bab adalah lantai yang berdiri di atas bab sebelumnya"),
    ("ruang angkasa", "naratif misi antariksa: fases perhitungan seperti manuver orbit"),
    ("lelang on-chain", "naratif pasar: perhitungan seperti strategi penawar di pasar komputasi"),
    ("kripta kuno", "naratif naskah: perhitungan seperti restorasi dokumen terenkripsi bertahap"),
    ("pabrik presisi", "naratif industri: setiap bab adalah lini produksi dengan quality control"),
]

def build(idx_total):
    d = random.choice(DOMAINS); a = random.choice(ASPECTS); t = random.choice(TASKS)
    c = random.sample(CONSTRAINTS, 3); th = random.choice(THEMES)
    n_lo, n_hi = random.randint(3, 9), random.randint(10, 97)
    M = random.choice([7, 11, 13, 17, 19, 23, 29])
    K = random.randint(2, 6)
    P = random.choice([0.618, 0.732, 0.809, 0.911])
    Q = random.choice([1.618, 2.414, 3.146, 4.236])
    dens = min(14, 8 + idx_total // 6)  # densitas bab naik seiring riwayat
    parts = []
    hdr = (f"Kerjakan laporan teknis berbahasa Indonesia bertema '{th[0]}' ({th[1]}). "
           f"Domain utama: {d[0]} — fokus: {d[1]}. Aspek wajib: {a[0]} ({a[1]}). "
           f"Tugas inti: {t}. Kendala mutlak: {'; '.join(c)}. Kerjakan {dens} bagian bernomor, "
           f"setiap bagian minimal 400 kata dengan perhitungan penuh.")
    parts.append(("PENDAHULUAN", hdr))
    parts.append((f"SOAL INTI A", 
        f"Temukan bilangan bulat positif terkecil N: habis dibagi {M}^3, N mod {K+9} = {n_lo}, "
        f"jumlah digit N = {24 + n_lo % 5}, dan N punya tepat {K+8} pembagi. "
        f"Buktikan keminimalan secara exhaustif: tabel kandidat yang ditolak satu per satu."))
    parts.append((f"SOAL INTI B",
        f"Untuk N di atas, hitung pasangan titik lattice 0<=x,y<=N dengan gcd(x,y)=1 memakai "
        f"tiga metode (gcd langsung, penjumlahan phi, inversi Mobius); implementasi Python lengkap "
        f"dengan unit test N=10 dan N=100; tabel jumlah operasi; analisis O-notation ketat."))
    parts.append((f"SOAL INTI C",
        f"Sistem relatif: dua wahana dengan percepatan proper {P} m/s^2 dan {Q} g selama fase berbeda; "
        f"hitung rapidity, gamma di setiap batas fase, waktu frame Bumi vs proper, doppler beacon "
        f"{550 + n_lo}nm, dengan 12 digit signifikan dan tabel fase per fase."))
    parts.append((f"SOAL INTI D",
        f"Analisis sandi: kunci panjang {K+7} berpola jarak prima; jelaskan indeks kebetulan langkah demi "
        f"langkah, kode Python chi-kuadrat, uji pada ciphertext buatan sendiri 80 huruf, dekripsi penuh."))
    parts.append((f"SOAL INTI E",
        f"Rancang sistem verifikasi pembayaran on-chain {n_hi*100} tx/detik konsistensi kuat: replikasi, "
        f"sharding, indexing, cache, backlog, disaster recovery, 3 skenario kegagalan + mitigasi."))
    for i in range(2, dens):
        dd, aa = random.choice(DOMAINS), random.choice(ASPECTS)
        parts.append((f"EKSPANSI {i}", 
            f"Pada domain {dd[0]} (fokus {aa[0]}): {random.choice(TASKS)}. "
            f"Gunakan parameter acak: n={random.randint(5,90)}, M={random.choice([3,5,7,11,13])}, "
            f"presisi {random.choice([8,10,12])} digit; kendala: {random.choice(CONSTRAINTS)}."))
    parts.append(("AUDIT DIRI", 
        f"Audit semua bagian: daftar asumsi, titik pembulatan, verifikasi ulang TIGA jawaban numerik "
        f"dengan metode independen; tabel status valid/diperbaiki; pernyataan keyakinan per jawaban."))
    body = ""
    for name, text in parts:
        body += f"\n\nBAGIAN {name} — {text}"
    return body

def quality(body):
    paras = [b for b in body.split("\n\n") if b.strip()]
    bab = len(paras)
    sents = [s.strip() for s in body.replace("\n", " ").split(".") if len(s.strip()) > 10]
    uniq = len(set(sents)) / max(1, len(sents))
    nums = sum(ch.isdigit() for ch in body)
    length = len(body)
    density = nums / max(1, length) * 1000  # digit per 1000 char
    ok = (length >= 3500 and bab >= 9 and uniq >= 0.55 and density >= 8.0)
    return ok, {"length": length, "bab": bab, "uniq_ratio": round(uniq, 3), 
                "density_digit_per_kchar": round(density, 1)}

def history():
    if not os.path.exists(HIST): return []
    return [json.loads(l) for l in open(HIST)]

def save(rec):
    with open(HIST, "a") as f:
        f.write(json.dumps(rec) + "\n")

def generate(tries=12):
    idx_total = len(history())
    for attempt in range(1, tries + 1):
        body = build(idx_total)
        h = hashlib.sha256(body.encode()).hexdigest()
        hist = history()
        if any(r["hash"] == h for r in hist):
            print(f"  attempt {attempt}: COLLISION (hash sama) -> regenerasi", file=sys.stderr)
            continue
        ok, m = quality(body)
        if not ok:
            print(f"  attempt {attempt}: GATE GAGAL {m} -> regenerasi", file=sys.stderr)
            continue
        return body, h, m, attempt
    return None, None, None, tries

if __name__ == "__main__":
    if "--test" in sys.argv:
        n = int(sys.argv[sys.argv.index("--test") + 1])
        hashes = set(); print(f"=== DRY-RUN: generate {n} prompt unik ===")
        for i in range(n):
            body, h, m, att = generate()
            if body is None:
                print(f"prompt {i+1}: GAGAL total (gerbang kualitas tidak lolos {att}x)"); continue
            hashes.add(h)
            save({"ts": time.time(), "hash": h, "metrics": m, "test": True})
            print(f"prompt {i+1}: UNIK sha256={h[:12]} attempt={att} metrics={m}")
        print(f"\n=== HASIL: {len(hashes)}/{n} unik — {'LOLOST: semua berbeda' if len(hashes)==n else 'ADA TABRAKAN'}")
        sys.exit(0 if len(hashes) == n else 1)
    # mode hunter: tulis file + metadata
    body, h, m, att = generate()
    if body is None:
        print(f"PROMPT EVOLUSI: gagal lolos gerbang kualitas {att}x — MENUNGGU, tidak open dengan prompt jelek")
        sys.exit(2)
    path = f"{OUTDIR}/prompt-{h[:12]}.txt"
    open(path, "w").write(body)
    save({"ts": time.time(), "hash": h, "metrics": m, "file": os.path.basename(path)})
    print(f"PROMPT GENERATED: {os.path.basename(path)} | metrics={m}")
    print(path)

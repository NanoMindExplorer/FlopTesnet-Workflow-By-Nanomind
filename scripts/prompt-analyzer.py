#!/usr/bin/env python3
"""prompt-analyzer.py — A/B test varian prompt: join prompt-variant.log (open) dengan
research-Gn.csv (delta voucher planck) dan receipt (settle/gagal), lalu rangking varian
berdasarkan voucher per sesi dan settle-rate. Output laporan siap-kirim (Indonesia)."""
import csv, glob, json, os
from datetime import datetime
from decimal import Decimal

W = "/root/flop"
E18 = Decimal(10**18)

def load_variants():
    rows = []
    for line in open(f"{W}/state/prompt-variant.log"):
        p = line.strip().split("|")
        if len(p) >= 3:
            rows.append((int(p[0]), p[1], p[2], p[3] if len(p) > 3 else ""))
    return rows

def load_deltas():
    ds = []
    for line in open(f"{W}/state/research-Gn.csv"):
        p = next(csv.reader([line]))
        if p and p[1] == "VOUCHER_DELTA":
            v = Decimal(p[3]) / E18
            ds.append((datetime.strptime(p[0], "%Y-%m-%d %H:%M:%S").timestamp(), v, p[2]))
    return ds

def load_outcomes():
    out = []
    for f in sorted(glob.glob(f"{W}/state/receipt-hunt-*.log")):
        ts = os.path.getmtime(f)
        oc = "PENDING"
        txt = open(f, errors="ignore").read()
        if '"cooperative": true' in txt: oc = "SETTLE"
        elif "TIMED_OUT" in txt: oc = "TIMEOUT"
        elif "SESSION_FAILED" in txt: oc = "FAILED"
        out.append((ts, oc))
    return out

variants = load_variants()
deltas = load_deltas()
outcomes = load_outcomes()

# stat per varian: jumlah open, settle (receipt SETTLE dalam 40 menit setelah open), delta voucher dalam window 40 menit
stats = {}
for ts, vname, escrow, miner in variants:
    s = stats.setdefault(vname, {"opens": 0, "settles": 0, "vouchers": Decimal(0), "escrow": Decimal(0)})
    s["opens"] += 1
    s["escrow"] += Decimal(escrow or 0)
    for ots, oc in outcomes:
        if 0 <= ots - ts <= 2400:
            if oc == "SETTLE":
                s["settles"] += 1
                break
    # voucher deltas yang muncul setelah open ini (sebelum open berikutnya)
    nxt = min([t for t, *_ in variants if t > ts], default=float("inf"))
    for dts, dv, _ in deltas:
        if ts < dts <= nxt:
            s["vouchers"] += dv

lines = ["", "📊 ANALISIS VARIAN PROMPT (A/B evolution):"]
for vname, s in sorted(stats.items(), key=lambda kv: -kv[1]["vouchers"]):
    sr = (s["settles"] / s["opens"] * 100) if s["opens"] else 0
    vp = s["vouchers"]
    vpf = (vp / s["escrow"] * 100) if s["escrow"] else Decimal(0)  # voucher per 100 FLOP escrow
    lines.append(f"- {vname}: open={s['opens']} settle={s['settles']} ({sr:.0f}%) voucher=+{vp:.5f} | voucher/100-escrow={vpf:.3f}")
best = max(stats.items(), key=lambda kv: kv[1]["vouchers"], default=None)
if best and best[1]["opens"] >= 2:
    lines.append(f"🏆 Varian terbaik sejauh ini: {best[0]} — pertimbangkan bobot lebih tinggi pada varian ini.")
else:
    lines.append("⏳ Data belum cukup (butuh >=2 sesi per varian untuk kesimpulan).")
print("\n".join(lines))

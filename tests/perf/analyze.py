"""Performans sonuçlarını özetler ve karşılaştırma grafikleri üretir (AC-07, AC-09).

Kullanım:
    python tests/perf/analyze.py results/perf/<koşu_klasörü>

Girdi : sysbench_<mimari>_<iş_yükü>_t<thread>.log, cpu_<aynı etiket>.csv
Çıktı : <koşu>/summary.csv, <koşu>/summary.md, <koşu>/graphs/*.png
        (grafikler için: pip install -r tests/perf/requirements.txt)

CPU notu: docker stats yüzdesi tek çekirdeğe göredir (2 CPU limitli konteyner en fazla %200).
"cpu_db_toplam" mimarinin tüm sunucu konteynerlerinin (bench hariç) ortalama CPU toplamıdır.
"""
import csv
import re
import sys
from collections import defaultdict
from pathlib import Path

LOG_RE = re.compile(r"sysbench_(?P<arch>proxysql|baseline)_(?P<wl>.+)_t(?P<t>\d+)\.log$")
FIELDS = [
    "mimari", "is_yuku", "thread", "sure_sn", "tps", "qps", "sorgu_toplam",
    "hata_sayisi", "hata_orani_pct", "yeniden_baglanma", "lat_ort_ms", "lat_p95_ms",
    "lat_max_ms", "cpu_db_toplam_pct", "cpu_proxysql_pct", "cpu_bench_pct",
]


def num(pattern, text, group=1):
    m = re.search(pattern, text, re.M)
    return float(m.group(group)) if m else None


def parse_sysbench(path: Path) -> dict:
    s = path.read_text(encoding="utf-8", errors="replace")
    queries = num(r"^\s*queries:\s+(\d+)", s)
    errors = num(r"^\s*ignored errors:\s+(\d+)", s) or 0.0
    attempted = (queries or 0) + errors
    return {
        "sure_sn": num(r"total time:\s+([\d.]+)s", s),
        "tps": num(r"^\s*transactions:\s+\d+\s+\(([\d.]+) per sec", s),
        "qps": num(r"^\s*queries:\s+\d+\s+\(([\d.]+) per sec", s),
        "sorgu_toplam": queries,
        "hata_sayisi": errors,
        "hata_orani_pct": round(100 * errors / attempted, 4) if attempted else None,
        "yeniden_baglanma": num(r"^\s*reconnects:\s+(\d+)", s),
        "lat_ort_ms": num(r"^\s*avg:\s+([\d.]+)", s),
        "lat_p95_ms": num(r"95th percentile:\s+([\d.]+)", s),
        "lat_max_ms": num(r"^\s*max:\s+([\d.]+)", s),
    }


def parse_cpu(path: Path) -> dict:
    per = defaultdict(list)
    if path.exists():
        with path.open(encoding="utf-8", errors="replace") as f:
            for row in csv.DictReader(f):
                try:
                    per[row["container"]].append(float(row["cpu_pct"].rstrip("%")))
                except (KeyError, ValueError):
                    pass
    avg = {c: sum(v) / len(v) for c, v in per.items() if v}
    db = sum(v for c, v in avg.items() if c != "vtys-bench")
    return {
        "cpu_db_toplam_pct": round(db, 1) if avg else None,
        "cpu_proxysql_pct": round(avg["vtys-proxysql"], 1) if "vtys-proxysql" in avg else None,
        "cpu_bench_pct": round(avg["vtys-bench"], 1) if "vtys-bench" in avg else None,
    }


def collect(run_dir: Path) -> list:
    rows = []
    for log in sorted(run_dir.glob("sysbench_*.log")):
        m = LOG_RE.search(log.name)
        if not m:
            continue
        tag = log.stem[len("sysbench_"):]
        row = {"mimari": m["arch"], "is_yuku": m["wl"], "thread": int(m["t"])}
        row.update(parse_sysbench(log))
        row.update(parse_cpu(run_dir / f"cpu_{tag}.csv"))
        rows.append(row)
    rows.sort(key=lambda r: (r["is_yuku"], r["mimari"], r["thread"]))
    return rows


def fmt(v, key=""):
    if v is None:
        return "-"
    if isinstance(v, float):
        return f"{v:.4f}" if key == "hata_orani_pct" else f"{v:,.2f}"
    return str(v)


def write_tables(rows, run_dir: Path):
    with (run_dir / "summary.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS)
        w.writeheader()
        w.writerows(rows)

    cols = ["mimari", "is_yuku", "thread", "qps", "tps", "lat_ort_ms", "lat_p95_ms",
            "hata_orani_pct", "cpu_db_toplam_pct", "cpu_proxysql_pct"]
    lines = ["| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
    lines += ["| " + " | ".join(fmt(r.get(c), c) for c in cols) + " |" for r in rows]

    # ProxySQL / baseline oranı (aynı iş yükü ve thread)
    idx = {(r["mimari"], r["is_yuku"], r["thread"]): r for r in rows}
    cmp_lines = []
    for (arch, wl, t), r in sorted(idx.items()):
        b = idx.get(("baseline", wl, t))
        if arch != "proxysql" or not b:
            continue
        def ratio(k):
            return f"{100 * (r[k] / b[k] - 1):+.1f}%" if r.get(k) and b.get(k) else "-"
        cmp_lines.append(f"| {wl} | {t} | {ratio('qps')} | {ratio('lat_ort_ms')} | {ratio('lat_p95_ms')} | {ratio('cpu_db_toplam_pct')} |")
    if cmp_lines:
        lines += ["", "ProxySQL mimarisinin baseline'a göre farkı:", "",
                  "| is_yuku | thread | QPS | ort. gecikme | P95 | CPU (toplam) |", "|---|---|---|---|---|---|"]
        lines += cmp_lines
    (run_dir / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


def plot(rows, run_dir: Path):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("\nmatplotlib yok, grafik atlandı (pip install -r tests/perf/requirements.txt)")
        return
    out = run_dir / "graphs"
    out.mkdir(exist_ok=True)
    colors = {"baseline": "#6b7280", "proxysql": "#2563eb"}
    labels = {"baseline": "Tek node (baseline)", "proxysql": "ProxySQL + 2 node"}
    metrics = [("qps", "QPS (sorgu/sn)"), ("lat_ort_ms", "Ortalama gecikme (ms)"),
               ("lat_p95_ms", "P95 gecikme (ms)"), ("cpu_db_toplam_pct", "Sunucu CPU (% çekirdek)"),
               ("hata_orani_pct", "Hata oranı (%)")]

    for wl in sorted({r["is_yuku"] for r in rows}):
        fig, axes = plt.subplots(1, len(metrics), figsize=(4.2 * len(metrics), 3.8))
        for ax, (key, title) in zip(axes, metrics):
            for arch in ("baseline", "proxysql"):
                pts = [(r["thread"], r[key]) for r in rows
                       if r["is_yuku"] == wl and r["mimari"] == arch and r.get(key) is not None]
                if pts:
                    xs, ys = zip(*pts)
                    ax.plot(xs, ys, marker="o", color=colors[arch], label=labels[arch])
            ax.set_title(title, fontsize=10)
            ax.set_xlabel("thread")
            ax.grid(alpha=0.3)
            ax.set_ylim(bottom=0)
        axes[0].legend(fontsize=8)
        fig.suptitle(f"{wl}: baseline ve ProxySQL karşılaştırması", fontsize=12)
        fig.tight_layout()
        fig.savefig(out / f"{wl}.png", dpi=150)
        plt.close(fig)

    # Özet çubuk grafik: en yüksek thread sayısında QPS ve P95
    tmax = max(r["thread"] for r in rows)
    wls = sorted({r["is_yuku"] for r in rows})
    fig, axes = plt.subplots(1, 2, figsize=(11, 4))
    for ax, (key, title) in zip(axes, [("qps", f"QPS ({tmax} thread)"), ("lat_p95_ms", f"P95 gecikme ms ({tmax} thread)")]):
        width = 0.38
        for i, arch in enumerate(("baseline", "proxysql")):
            vals = [next((r[key] or 0 for r in rows if r["is_yuku"] == wl and r["mimari"] == arch
                          and r["thread"] == tmax), 0) for wl in wls]
            xs = [j + (i - 0.5) * width for j in range(len(wls))]
            bars = ax.bar(xs, vals, width, color=colors[arch], label=labels[arch])
            ax.bar_label(bars, fmt="%.0f", fontsize=7)
        ax.set_xticks(range(len(wls)), wls, fontsize=8)
        ax.set_title(title, fontsize=10)
        ax.grid(axis="y", alpha=0.3)
    axes[0].legend(fontsize=8)
    fig.tight_layout()
    fig.savefig(out / "ozet.png", dpi=150)
    plt.close(fig)
    print(f"\nGrafikler: {out}")


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    run_dir = Path(sys.argv[1])
    rows = collect(run_dir)
    if not rows:
        sys.exit(f"{run_dir} içinde sysbench_*.log bulunamadı")
    write_tables(rows, run_dir)
    plot(rows, run_dir)


if __name__ == "__main__":
    main()

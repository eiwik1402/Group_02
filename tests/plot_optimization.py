# Draw the Chapter 1 chart from results/stats/optimization.csv
#   python3 tests/plot_optimization.py
import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parent.parent
rows = list(csv.DictReader(open(ROOT / "results/stats/optimization.csv", encoding="utf-8")))
datasets = list(dict.fromkeys(r["dataset"] for r in rows))
variants = [("basic", "Basic", "#9aa5b1"), ("pruning", "Early pruning only", "#4c8bd6"),
            ("optimized", "Early pruning + buffer reuse", "#1f4e8c")]
val = {(r["dataset"], r["variant"]): r for r in rows}

fig, axes = plt.subplots(1, 2, figsize=(12, 4.2))
w = 0.27
for ax, key, title in [(axes[0], "time_s", "Mining time relative to basic (%)"),
                       (axes[1], "alloc_mb", "Total allocation relative to basic (%)")]:
    for k, (v, label, color) in enumerate(variants):
        ys = [100 * float(val[d, v][key]) / float(val[d, "basic"][key]) for d in datasets]
        bars = ax.bar([i + (k - 1) * w for i in range(len(datasets))], ys, w, label=label, color=color)
        if v == "optimized":
            for b, y in zip(bars, ys):
                ax.text(b.get_x() + b.get_width() / 2, y + 2, f"{y:.0f}", ha="center", fontsize=8)
    ax.set_xticks(range(len(datasets)), datasets, rotation=20)
    ax.set_title(title, fontsize=11)
    ax.axhline(100, color="#555", lw=0.8, ls="--")
    ax.set_ylim(0, 125)
    ax.spines[["top", "right"]].set_visible(False)
fig.legend(*axes[0].get_legend_handles_labels(), frameon=False, fontsize=9, loc="upper center", ncol=3)
fig.tight_layout(rect=(0, 0, 1, 0.92))
out = ROOT / "results/figures/optimization_relative"
fig.savefig(f"{out}.png", dpi=160)
fig.savefig(f"{out}.pdf")
print(f"Saved {out}.png and .pdf")

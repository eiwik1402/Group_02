"""Draw the Chapter 2 figures from a benchmark results directory."""

import argparse
import csv
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter, StrMethodFormatter

ROOT = Path(__file__).resolve().parents[1]
DATASET_LABELS = {"chess": "Chess", "mushrooms": "Mushroom", "retail": "Retail",
                  "T10I4D100K": "T10I4D100K"}
JULIA_COLOR = "#0072B2"
SPMF_COLOR = "#D55E00"


def axis_style(ax, xlabel, ylabel):
    ax.set(xlabel=xlabel, ylabel=ylabel, ylim=(0, None))
    ax.grid(axis="y", alpha=0.25)
    ax.set_axisbelow(True)
    ax.spines[["top", "right"]].set_visible(False)


def save(fig, directory, name):
    fig.savefig(directory / f"{name}.pdf")
    fig.savefig(directory / f"{name}.png", dpi=180)
    plt.close(fig)


def plot_time(ax, rows, x_col, label, color, marker="o", x_scale=1, show_sd=False):
    x = [float(row[x_col]) * x_scale for row in rows]
    center = [float(row["time_s"]) for row in rows]
    if show_sd:
        errors = [float(row["time_sd_s"]) for row in rows] if all(row["time_sd_s"] for row in rows) else None
    else:
        errors = [
            [value - float(row["time_q1_s"]) for row, value in zip(rows, center)],
            [float(row["time_q3_s"]) - value for row, value in zip(rows, center)],
        ]
    ax.errorbar(x, center, yerr=errors, marker=marker, capsize=3, linewidth=1.6,
                label=label, color=color)


def plot_minsup(groups, directory, metric):
    names = list(groups)
    cols = min(2, len(names))
    nrows = (len(names) + cols - 1) // cols
    fig, axes = plt.subplots(nrows, cols, figsize=(4.3 * cols, 3.05 * nrows),
                             squeeze=False, layout="constrained")
    for name, ax in zip(names, axes.flat):
        rows = groups[name]
        julia = sorted((row for row in rows if row["variant"] == "optimized"),
                       key=lambda row: float(row["minsup"]))
        x = [100 * float(row["minsup"]) for row in julia]
        if metric == "time":
            spmf = sorted((row for row in rows if row["variant"] == "spmf"),
                          key=lambda row: float(row["minsup"]))
            plot_time(ax, julia, "minsup", "Julia (optimized)", JULIA_COLOR, x_scale=100, show_sd=True)
            plot_time(ax, spmf, "minsup", "SPMF", SPMF_COLOR, marker="s", x_scale=100, show_sd=True)
            ylabel = "Read, mine and write (seconds)"
            ax.legend(frameon=False, fontsize=9)
        else:
            ax.plot(x, [int(row["itemsets"]) for row in julia], marker="o", color=JULIA_COLOR)
            ax.yaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
            ylabel = "Frequent itemsets"
        axis_style(ax, "minsup (%)", ylabel)
        ax.set(title=DATASET_LABELS[name], xticks=x)
        ax.xaxis.set_major_formatter(StrMethodFormatter("{x:g}"))
        ax.invert_xaxis()
    for ax in list(axes.flat)[len(names):]:
        ax.set_visible(False)
    filename = "time_vs_minsup" if metric == "time" else "itemsets_vs_minsup"
    save(fig, directory, filename)


def plot_memory(rows, directory):
    fig, ax = plt.subplots(figsize=(7.9, 3.8), layout="constrained")
    groups = defaultdict(dict)
    for row in rows:
        groups[row["dataset"]][row["variant"]] = row
    for variant, offset, label, color in [
        ("basic", -0.19, "Julia (basic)", SPMF_COLOR),
        ("optimized", 0.19, "Julia (optimized)", JULIA_COLOR),
    ]:
        peaks = [float(variants[variant]["peak_rss_mib"]) for variants in groups.values()]
        bars = ax.bar([i + offset for i in range(len(peaks))], peaks, width=0.36,
                      label=label, color=color)
        ax.bar_label(bars, fmt="%.0f", padding=3, fontsize=9)
    labels = [f"{DATASET_LABELS[name]}\n{100 * float(variants['basic']['minsup']):g}%"
              for name, variants in groups.items()]
    ax.set_xticks(range(len(labels)), labels)
    axis_style(ax, "Dataset and minsup", "Peak RSS (MiB)")
    ax.set_ylim(0, 1.18 * max(float(row["peak_rss_mib"]) for row in rows))
    ax.legend(frameon=False)
    save(fig, directory, "peak_memory")


def plot_scalability(rows, directory):
    fig, ax = plt.subplots(figsize=(6.6, 4.0), layout="constrained")
    rows = sorted(rows, key=lambda row: int(row["transactions"]))
    x = [int(row["transactions"]) for row in rows]
    plot_time(ax, rows, "transactions", "Julia (optimized)", JULIA_COLOR)
    if len(rows) > 1:
        end = float(rows[-1]["time_s"])
        ax.plot(x, [end * size / x[-1] for size in x], linestyle="--",
                color="#6B7280", label="Linear reference (100%)")
    axis_style(ax, "Transactions", "Mining runtime (seconds)")
    ax.set(title=f"Accidents · minsup {100 * float(rows[0]['minsup']):g}%", xticks=x)
    ax.xaxis.set_major_formatter(FuncFormatter(lambda value, _: f"{value / 1000:.0f}k"))
    ax.legend(frameon=False)
    save(fig, directory, "scalability_time")


def plot_length(rows, directory):
    fig, (timing, counts) = plt.subplots(1, 2, figsize=(8.6, 3.35), layout="constrained")
    rows = sorted(rows, key=lambda row: float(row["avg_length"]))
    x = [float(row["avg_length"]) for row in rows]
    plot_time(timing, rows, "avg_length", "Julia (optimized)", JULIA_COLOR)
    counts.plot(x, [int(row["itemsets"]) for row in rows], marker="o", color=JULIA_COLOR)
    axis_style(timing, "Average transaction length (items)", "Mining runtime (seconds)")
    axis_style(counts, "Average transaction length (items)", "Frequent itemsets")
    counts.yaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
    for ax in (timing, counts):
        ax.set_xticks(x)
    fig.suptitle(f"Synthetic data · {int(rows[0]['transactions']):,} transactions · "
                 f"minsup {100 * float(rows[0]['minsup']):g}%")
    save(fig, directory, "transaction_length")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results_dir", nargs="?", type=Path, default=ROOT / "results")
    results = parser.parse_args().results_dir
    with (results / "stats" / "benchmark.csv").open(encoding="utf-8", newline="") as source:
        rows = list(csv.DictReader(source))
    directory = results / "figures"
    directory.mkdir(parents=True, exist_ok=True)

    minsup_groups = defaultdict(list)
    for row in rows:
        if row["experiment"] == "minsup":
            minsup_groups[row["dataset"]].append(row)
    if minsup_groups:
        plot_minsup(minsup_groups, directory, "time")
        plot_minsup(minsup_groups, directory, "itemsets")
    for experiment, plot in (
        ("peak_memory", plot_memory), ("scalability", plot_scalability),
        ("transaction_length", plot_length),
    ):
        selected = [row for row in rows if row["experiment"] == experiment]
        if selected:
            plot(selected, directory)
    print(f"PNG and PDF charts: {directory}")


if __name__ == "__main__":
    main()

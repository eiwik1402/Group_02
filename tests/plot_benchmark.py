"""Draw the Chapter 2 figures from a benchmark results directory."""

import argparse
import csv
import sys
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


def plot_time(ax, rows, x_col, label, color, marker="o", x_scale=1, prefix="time"):
    """Vẽ trung bình ± độ lệch chuẩn hoặc trung vị với hai tứ phân vị."""
    x = [float(row[x_col]) * x_scale for row in rows]
    center = [float(row[f"{prefix}_s"]) for row in rows]
    lower, upper = [], []
    for row, value in zip(rows, center):
        sd = row.get(f"{prefix}_sd_s")
        if sd:
            lower.append(float(sd))
            upper.append(float(sd))
        else:
            lower.append(value - float(row[f"{prefix}_q1_s"]))
            upper.append(float(row[f"{prefix}_q3_s"]) - value)
    ax.errorbar(x, center, yerr=[lower, upper], marker=marker, capsize=3, linewidth=1.6,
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
            plot_time(ax, julia, "minsup", "Julia optimized", JULIA_COLOR, x_scale=100)
            plot_time(ax, spmf, "minsup", "SPMF", SPMF_COLOR, marker="s", x_scale=100)
            ylabel = ("Read + mine + write after warm-up (s)"
                      if all(row.get("time_sd_s") for row in julia + spmf) else "Runtime (s)")
            ax.legend(frameon=False, fontsize=9)
        else:
            ax.plot(x, [int(row["itemsets"]) for row in julia], marker="o", color=JULIA_COLOR)
            ax.yaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
            ylabel = "Frequent itemset count"
        axis_style(ax, "minsup (%)", ylabel)
        ax.set(title=DATASET_LABELS[name], xticks=x)
        ax.xaxis.set_major_formatter(StrMethodFormatter("{x:g}"))
        ax.invert_xaxis()
    for ax in list(axes.flat)[len(names):]:
        ax.set_visible(False)
    filename = "time_vs_minsup" if metric == "time" else "itemsets_vs_minsup"
    save(fig, directory, filename)


def minsup_axes(count, width=4.3, height=3.05):
    cols = min(2, count)
    nrows = (count + cols - 1) // cols
    return plt.subplots(nrows, cols, figsize=(width * cols, height * nrows),
                        squeeze=False, layout="constrained")


def finish_minsup_axis(ax, name, x):
    ax.set(title=DATASET_LABELS[name], xticks=x)
    ax.xaxis.set_major_formatter(StrMethodFormatter("{x:g}"))
    ax.invert_xaxis()


def plot_internal_time(groups, directory):
    """Thời gian nội bộ theo minsup, không gồm khởi động JVM/Julia và JIT."""
    names = list(groups)
    fig, axes = minsup_axes(len(names))
    for name, ax in zip(names, axes.flat):
        rows = sorted(groups[name], key=lambda row: float(row["minsup"]))
        plot_time(ax, rows, "minsup", "Julia (read + mine + write)", JULIA_COLOR,
                  x_scale=100, prefix="julia_internal")
        plot_time(ax, rows, "minsup", "Julia (mine only)", "#56B4E9", marker="^",
                  x_scale=100, prefix="julia_mine")
        plot_time(ax, rows, "minsup", "SPMF (Total time)", SPMF_COLOR, marker="s",
                  x_scale=100, prefix="spmf_internal")
        axis_style(ax, "minsup (%)", "Internal runtime (s, log scale)")
        ax.set_yscale("log")
        ax.autoscale(axis="y")
        finish_minsup_axis(ax, name, [100 * float(row["minsup"]) for row in rows])
        ax.legend(frameon=False, fontsize=8)
    for ax in list(axes.flat)[len(names):]:
        ax.set_visible(False)
    save(fig, directory, "mining_time_vs_minsup")


def plot_work(groups, directory):
    """Khối lượng công việc bên trong theo minsup, so với số tập đầu ra."""
    names = list(groups)
    fig, axes = minsup_axes(len(names), width=4.6, height=3.2)
    for name, ax in zip(names, axes.flat):
        rows = sorted(groups[name], key=lambda row: float(row["minsup"]))
        x = [100 * float(row["minsup"]) for row in rows]
        ax.plot(x, [int(row["ninfo_reads"]) / 1e6 for row in rows], marker="o",
                color=JULIA_COLOR, label="N-info reads (M)")
        ax.plot(x, [int(row["candidates"]) / 1e6 for row in rows], marker="^",
                linestyle="--", color="#56B4E9", label="Candidates (M)")
        # Lượt đọc lớn hơn số ứng viên hàng trăm lần, nên dùng thang log.
        axis_style(ax, "minsup (%)", "Millions (log scale)")
        ax.set_yscale("log")
        ax.autoscale(axis="y")
        out = ax.twinx()
        out.plot(x, [int(row["itemsets"]) for row in rows], marker="s",
                 color=SPMF_COLOR, label="Frequent itemsets")
        out.set_ylabel("Frequent itemset count", color=SPMF_COLOR)
        out.set_ylim(0, None)
        out.yaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
        out.spines[["top"]].set_visible(False)
        finish_minsup_axis(ax, name, x)
        left, right = ax.get_legend_handles_labels(), out.get_legend_handles_labels()
        ax.legend(left[0] + right[0], left[1] + right[1], frameon=False, fontsize=8)
    for ax in list(axes.flat)[len(names):]:
        ax.set_visible(False)
    save(fig, directory, "work_vs_minsup")


def plot_memory(rows, directory):
    fig, ax = plt.subplots(figsize=(7.9, 3.8), layout="constrained")
    groups = defaultdict(dict)
    for row in rows:
        groups[row["dataset"]][row["variant"]] = row
    for variant, offset, label, color in [
        ("basic", -0.19, "Julia basic", SPMF_COLOR),
        ("optimized", 0.19, "Julia optimized", JULIA_COLOR),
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


def plot_scalability(rows, directory, work=()):
    fig, ax = plt.subplots(figsize=(6.6, 4.0), layout="constrained")
    rows = sorted(rows, key=lambda row: int(row["transactions"]))
    x = [int(row["transactions"]) for row in rows]
    plot_time(ax, rows, "transactions", "Julia optimized", JULIA_COLOR)
    if len(rows) > 1:
        end = float(rows[-1]["time_s"])
        ax.plot(x, [end * size / x[-1] for size in x], linestyle="--",
                color="#6B7280", label="Linear reference (100%)")
    axis_style(ax, "Number of transactions", "Mining runtime (s)")
    ax.set(title=f"Accidents · minsup {100 * float(rows[0]['minsup']):g}%", xticks=x)
    ax.xaxis.set_major_formatter(FuncFormatter(lambda value, _: f"{value / 1000:.0f}k"))
    handles, labels = ax.get_legend_handles_labels()
    nodes = {int(row["transactions"]): int(row["bmc_nodes"]) for row in work}
    if nodes and all(size in nodes for size in x):
        # Trục phụ: số nút BMC-tree, để thấy cây tăng chậm hơn số giao dịch.
        tree = ax.twinx()
        tree.plot(x, [nodes[size] for size in x], marker="D", color=SPMF_COLOR,
                  label="BMC-tree nodes")
        tree.set_ylabel("BMC-tree nodes", color=SPMF_COLOR)
        tree.set_ylim(0, None)
        tree.yaxis.set_major_formatter(StrMethodFormatter("{x:,.0f}"))
        tree.spines[["top"]].set_visible(False)
        extra = tree.get_legend_handles_labels()
        handles, labels = handles + extra[0], labels + extra[1]
    ax.legend(handles, labels, frameon=False, loc="upper left")
    save(fig, directory, "scalability_time")


def plot_length(rows, directory):
    fig, (timing, counts) = plt.subplots(1, 2, figsize=(8.6, 3.35), layout="constrained")
    rows = sorted(rows, key=lambda row: float(row["avg_length"]))
    x = [float(row["avg_length"]) for row in rows]
    plot_time(timing, rows, "avg_length", "Julia optimized", JULIA_COLOR)
    counts.plot(x, [int(row["itemsets"]) for row in rows], marker="o", color=JULIA_COLOR)
    axis_style(timing, "Average transaction length (items)", "Mining runtime (s)")
    axis_style(counts, "Average transaction length (items)", "Frequent itemset count")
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
    # Thời gian nội bộ và bộ đếm công việc nằm trong benchmark_diagnostics.csv.
    work = []
    work_path = results / "stats" / "benchmark_diagnostics.csv"
    if work_path.exists():
        with work_path.open(encoding="utf-8", newline="") as source:
            work = list(csv.DictReader(source))
    work_groups = defaultdict(list)
    for row in work:
        if row["experiment"] == "minsup":
            work_groups[row["dataset"]].append(row)
    if work_groups:
        plot_internal_time(work_groups, directory)
        plot_work(work_groups, directory)

    for experiment, plot in (("peak_memory", plot_memory), ("transaction_length", plot_length)):
        selected = [row for row in rows if row["experiment"] == experiment]
        if selected:
            plot(selected, directory)
    scalability = [row for row in rows if row["experiment"] == "scalability"]
    if scalability:
        plot_scalability(scalability, directory,
                         [row for row in work if row["experiment"] == "scalability"])
    sys.stdout.reconfigure(encoding="utf-8")  # console Windows mặc định cp1252
    print(f"Biểu đồ PNG và PDF: {directory}")


if __name__ == "__main__":
    main()

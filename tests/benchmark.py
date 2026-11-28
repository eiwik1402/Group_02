"""Measure post-warm-up read, mine and write time of Julia optimized and SPMF."""

import argparse
import csv
from contextlib import ExitStack, contextmanager, suppress
from datetime import datetime
from hashlib import sha256
import os
from pathlib import Path
import platform
from shutil import which
from statistics import mean, stdev
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
WORKERS = Path(__file__).resolve().with_name("benchmark_workers")
JAR = ROOT / "spmf" / "spmf.jar"
JAVA_WORKER = "ca.pfv.spmf.algorithms.frequentpatterns.negFIN.SpmfBenchmark"
JULIA = [os.environ.get("JULIA", "julia"), "--startup-file=no", "--threads=1", f"--project={ROOT}"]
JAVA = [os.environ.get("JAVA", "java"), "-Xmx4g", "-XX:ActiveProcessorCount=1"]
REPEATS = 10
MIN_WARMUP = 8
QUIET_STREAK = 3
MAX_PAIRS_PER_PHASE = 100
VARIANTS = {"julia": "optimized", "spmf": "spmf"}
CORRECTNESS_FIELDS = (
    "dataset", "minsup", "variant", "spmf_itemsets", "julia_itemsets", "matched",
    "wrong_support", "missing", "extra", "precision", "recall",
)


def capture(args):
    return subprocess.check_output(args, cwd=ROOT, text=True, stderr=subprocess.STDOUT).strip()


def java_compiler():
    executable = which(JAVA[0])
    sibling = Path(executable).resolve().with_name("javac") if executable else None
    fallback = str(sibling) if sibling and sibling.is_file() else "javac"
    return os.environ.get("JAVAC", fallback)


@contextmanager
def worker(args):
    with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          cwd=ROOT, text=True, encoding="utf-8", bufsize=1) as child:
        try:
            yield child
        finally:
            with suppress(BrokenPipeError):
                child.stdin.close()
            try:
                child.wait(timeout=15)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
        if child.returncode:
            raise RuntimeError(f"Worker {Path(args[0]).name} exited with code {child.returncode}")


def run_one(child):
    child.stdin.write("RUN\n")
    child.stdin.flush()
    for line in child.stdout:
        if line.startswith("RESULT,"):
            _, elapsed, compile_time, gc, itemsets, threshold = line.strip().split(",")
            return dict(elapsed_s=float(elapsed), compile_s=float(compile_time),
                        gc_s=float(gc), itemsets=int(itemsets), minsup_count=int(threshold))
    raise RuntimeError("Worker stopped before returning a result")


def read_output(path):
    counts = {}
    with path.open(encoding="utf-8") as stream:
        for line in stream:
            line = line.strip()
            if not line or line[0] in "#%@":
                continue
            items, count = line.split("#SUP:")
            key = tuple(sorted(map(int, items.split())))
            if key in counts:
                raise ValueError(f"Duplicate itemset in {path}: {key}")
            counts[key] = int(count)
    return counts


def verify_output(paths, expected_count):
    julia, spmf = (read_output(paths[name]) for name in ("julia", "spmf"))
    if julia != spmf or len(julia) != expected_count:
        common = julia.keys() & spmf.keys()
        wrong = sum(julia[key] != spmf[key] for key in common)
        raise ValueError(
            f"Results differ: {len(spmf) - len(common)} missing, {len(julia) - len(common)} extra, "
            f"{wrong} wrong supports; Julia {len(julia)}, SPMF {len(spmf)}, counter {expected_count}"
        )
    digest = sha256()
    for items, count in sorted(julia.items()):
        digest.update(f"{' '.join(map(str, items))} #SUP: {count}\n".encode())
    return digest.hexdigest()


def measure_config(dataset, minsup, check_basic, index, directory, raw, *, smoke=False):
    source = ROOT / "data" / "benchmark" / f"{dataset}.txt"
    outputs = {name: directory / f"{name}.txt" for name in ("julia", "spmf")}
    commands = {
        "julia": [*JULIA, str(WORKERS / "julia_worker.jl"), str(source), str(outputs["julia"]), minsup],
        "spmf": [*JAVA, "-cp", os.pathsep.join((str(directory), str(JAR))), JAVA_WORKER,
                 str(source), str(outputs["spmf"]), minsup],
    }

    with ExitStack() as stack:
        children = {name: stack.enter_context(worker(cmd)) for name, cmd in commands.items()}
        pair = 0
        expected = None

        def sample(phase):
            nonlocal pair, expected
            pair += 1
            order = ("julia", "spmf") if (pair + index) % 2 == 0 else ("spmf", "julia")
            measurements = {name: run_one(children[name]) for name in order}
            counts = {(row["itemsets"], row["minsup_count"]) for row in measurements.values()}
            if len(counts) != 1:
                raise ValueError(f"Itemset count or absolute threshold differs on {dataset} @ {minsup}")
            (current,) = counts
            if expected is not None and current != expected:
                raise ValueError(f"Itemset count or threshold changed between runs on {dataset} @ {minsup}")
            expected = current
            quiet = all(row["compile_s"] == 0 for row in measurements.values())
            for position, (name, row) in enumerate(measurements.items(), 1):
                raw.append(dict(dataset=dataset, minsup=minsup, phase=phase, pair=pair,
                                order=position, variant=name, used=int(phase == "measure" and (quiet or smoke)),
                                **row))
            return quiet, measurements

        min_warmup = 1 if smoke else MIN_WARMUP
        required_streak = 0 if smoke else QUIET_STREAK
        repeats = 1 if smoke else REPEATS

        quiet_streak = 0
        for warmup in range(1, MAX_PAIRS_PER_PHASE + 1):
            quiet, _ = sample("warmup")
            quiet_streak = quiet_streak + 1 if quiet else 0
            if warmup >= min_warmup and quiet_streak >= required_streak:
                break
        else:
            raise RuntimeError(f"JIT counters did not stabilise on {dataset} @ {minsup}")

        digest = verify_output(outputs, expected[0])
        accepted = []
        for attempts in range(1, MAX_PAIRS_PER_PHASE + 1):
            quiet, measurements = sample("measure")
            if quiet or smoke:
                accepted.append(measurements)
            if len(accepted) == repeats:
                break
        else:
            raise RuntimeError(f"Only {len(accepted)} valid pairs collected on {dataset} @ {minsup}")

        if verify_output(outputs, expected[0]) != digest:
            raise ValueError(f"Itemsets or supports changed on {dataset} @ {minsup}")

    itemsets, threshold = expected
    if check_basic:
        basic = directory / "basic.txt"
        subprocess.run([*JULIA, str(ROOT / "main.jl"), str(source), str(basic), minsup],
                       cwd=ROOT, stdout=subprocess.DEVNULL, check=True)
        if verify_output({"julia": basic, "spmf": outputs["spmf"]}, itemsets) != digest:
            raise ValueError(f"The basic version gives different results on {dataset} @ {minsup}")

    summary = dict(dataset=dataset, minsup=minsup, minsup_count=threshold,
                   itemsets=itemsets, support_sha256=digest, warmup_pairs=warmup,
                   measured_pairs=repeats, excluded_jit_pairs=attempts - repeats)
    for name in ("julia", "spmf"):
        times = [pair[name]["elapsed_s"] for pair in accepted]
        summary[f"{name}_mean_s"] = mean(times)
        summary[f"{name}_sd_s"] = stdev(times) if len(times) > 1 else None
    return summary


def environment(grid, started, *, smoke=False):
    input_paths = [ROOT / "data" / "benchmark" / f"{name}.txt" for name in dict.fromkeys(n for n, _, _ in grid)]
    source_paths = [Path(__file__).resolve(), ROOT / "tests/configs.jl",
                    WORKERS / "julia_worker.jl", WORKERS / "SpmfBenchmark.java"]
    paths = [JAR, *input_paths, *source_paths]
    protocol = (
        ["Smoke test: one warm-up pair and one measured pair. JIT may be included."]
        if smoke else [
            f"Warm-up: at least {MIN_WARMUP} pairs and {QUIET_STREAK} consecutive pairs without observed JIT.",
            f"Measurement: arithmetic mean and sample SD over {REPEATS} accepted pairs per configuration.",
            "A pair is accepted when both compile-time counters report zero extra time in the timed call.",
        ]
    )
    return "\n".join([
        f"Started: {started}",
        f"Completed: {datetime.now().astimezone().isoformat(timespec='seconds')}",
        f"Commit: {capture(['git', 'rev-parse', 'HEAD'])}",
        f"OS: {platform.platform()}",
        f"CPU: {platform.processor() or platform.machine()} ({os.cpu_count()} logical CPUs)",
        f"Python: {platform.python_version()}",
        capture([JULIA[0], "--version"]),
        capture([JAVA[0], "--version"]),
        "Julia flags: --startup-file=no --threads=1",
        f"Java flags: {' '.join(JAVA[1:])}",
        "One resident process per runtime per configuration. Sequential pairs alternate first runtime.",
        "Timed scope: read data, mine, and write/close output. Runtime GC and warm OS file cache.",
        *protocol,
        "Julia @timed compile_time and JVM CompilationMXBean, with millisecond JVM granularity.",
        "Full normalized itemset/support validation before and after measurement for each configuration.",
        "SHA-256:",
        *(f"  {sha256(path.read_bytes()).hexdigest()}  {path.relative_to(ROOT)}" for path in paths),
        "",
    ])


def prepend_rows(path, new_rows):
    with path.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        fields = reader.fieldnames
        old_rows = list(reader)
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(new_rows)
        writer.writerows(old_rows)


def write_results(stats, summaries, raw, checks):
    with (stats / "benchmark_datasets.csv").open(encoding="utf-8", newline="") as stream:
        profiles = {row["dataset"]: row for row in csv.DictReader(stream)}

    def config(row):
        dataset = row["dataset"]
        profile = profiles[dataset]
        return dict(experiment="minsup", dataset=dataset, minsup=row["minsup"], fraction=1.0,
                    transactions=profile["transactions"], avg_length=profile["avg_length"],
                    itemsets=row["itemsets"])

    summary_rows = []
    for row in summaries:
        for name, variant in VARIANTS.items():
            summary_rows.append(dict(
                **config(row), variant=variant, repetitions=row["measured_pairs"],
                time_s=row[f"{name}_mean_s"], time_statistic="mean", time_sd_s=row[f"{name}_sd_s"],
                minsup_count=row["minsup_count"], support_sha256=row["support_sha256"],
                warmup_pairs=row["warmup_pairs"], excluded_jit_pairs=row["excluded_jit_pairs"],
            ))
    prepend_rows(stats / "benchmark.csv", summary_rows)
    run_rows = [
        dict(**config(row), variant=VARIANTS[row["variant"]], run=row["pair"], time_s=row["elapsed_s"],
             phase=row["phase"], order=row["order"], used=row["used"], compile_s=row["compile_s"],
             gc_s=row["gc_s"], minsup_count=row["minsup_count"])
        for row in raw
    ]
    prepend_rows(stats / "benchmark_runs.csv", run_rows)
    with (stats / "benchmark_correctness.csv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, CORRECTNESS_FIELDS, lineterminator="\n")
        writer.writeheader()
        for row, check_basic in zip(summaries, checks):
            count = row["itemsets"]
            for variant in (("optimized", "basic") if check_basic else ("optimized",)):
                writer.writerow(dict(
                    dataset=row["dataset"], minsup=row["minsup"], variant=variant,
                    spmf_itemsets=count, julia_itemsets=count, matched=count, wrong_support=0,
                    missing=0, extra=0, precision=1.0, recall=1.0,
                ))


def benchmark(stats, grid, *, smoke=False):
    started = datetime.now().astimezone().isoformat(timespec="seconds")
    summaries, raw = [], []
    with TemporaryDirectory(prefix="workers-", dir=stats) as temporary:
        work = Path(temporary)
        subprocess.run([java_compiler(), "-cp", str(JAR), "-d", str(work), str(WORKERS / "SpmfBenchmark.java")],
                       cwd=ROOT, check=True)
        for index, (name, minsup, check_basic) in enumerate(grid, 1):
            print(f"[{index}/{len(grid)}] {name} @ {minsup}", flush=True)
            result = measure_config(name, minsup, check_basic, index, work, raw, smoke=smoke)
            summaries.append(result)
            detail = ("measurement may include JIT" if smoke else
                      f"{result['excluded_jit_pairs']} pairs excluded due to JIT")
            print(
                f"  Julia {result['julia_mean_s']:.4f} s, SPMF {result['spmf_mean_s']:.4f} s "
                f"({result['itemsets']} itemsets, {result['warmup_pairs']} warm-up pairs, {detail})",
                flush=True,
            )
    write_results(stats, summaries, raw, [check for _, _, check in grid])
    with (stats / "benchmark_environment.txt").open("a", encoding="utf-8") as stream:
        stream.write("\nTime and correctness by minsup\n")
        stream.write(environment(grid, started, smoke=smoke))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--smoke", action="store_true", help="Run one warm-up pair and one measured pair")
    parser.add_argument("stats", type=Path)
    parser.add_argument("config", nargs="+", help="dataset,minsup,check_basic")
    args = parser.parse_args()
    grid = [(name, minsup, check == "1") for name, minsup, check in
            (config.split(",") for config in args.config)]
    benchmark(args.stats, grid, smoke=args.smoke)


if __name__ == "__main__":
    main()

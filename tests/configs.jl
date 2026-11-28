# (dataset, minsup) configurations shared by the SPMF comparison and the benchmarks.
# SPMF reference result files: tests/spmf_reference/<name>_<minsup>.txt
const ROOT = normpath(joinpath(@__DIR__, ".."))

const CONFIGS = [
    ("chess",      0.70),
    ("mushrooms",  0.20),
    ("connect",    0.90),
    ("pumsb",      0.85),
    ("retail",     0.005),
    ("T10I4D100K", 0.005),
    ("accidents",  0.60),
]

dataset_path(name) = joinpath(ROOT, "data", "benchmark", "$name.txt")
reference_path(name, minsup) = joinpath(ROOT, "tests", "spmf_reference", "$(name)_$(minsup).txt")

# ----------------------------------------------------------------------------
# Benchmark configurations (tests/test_benchmark.jl)
# ----------------------------------------------------------------------------

# Four datasets for the minsup study. The middle threshold is also used to measure peak RAM.
const BENCH_MINSUPS = [
    ("chess",      [0.80, 0.75, 0.70, 0.675, 0.65]),
    ("mushrooms",  [0.40, 0.30, 0.20, 0.175, 0.15]),
    ("retail",     [0.010, 0.0075, 0.005, 0.004, 0.003]),
    ("T10I4D100K", [0.0125, 0.010, 0.005, 0.004, 0.003]),
]

const BENCH_SCALABILITY = ("accidents", 0.60)
const BENCH_FRACTIONS = [0.10, 0.25, 0.50, 0.75, 1.0]
const BENCH_LENGTHS = [5, 10, 15, 20, 25]
const SYNTHETIC_TRANSACTIONS = 20_000
const SYNTHETIC_ITEMS = 128
const SYNTHETIC_MINSUP = 0.025

const STATS_DIR = joinpath(ROOT, "results", "stats")

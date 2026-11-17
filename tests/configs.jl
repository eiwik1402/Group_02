# Các cấu hình (CSDL, minsup) dùng chung cho so khớp SPMF và benchmark.
# File kết quả tham chiếu SPMF: tests/spmf_reference/<tên>_<minsup>.txt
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
# Cấu hình benchmark (tests/test_benchmark.jl)
# ----------------------------------------------------------------------------

# Thí nghiệm 1 (thời gian và bộ nhớ theo minsup): các mức minsup của từng CSDL, giảm dần.
const BENCH_MINSUPS = [
    ("chess",      [0.90, 0.80, 0.70, 0.60]),
    ("mushrooms",  [0.40, 0.30, 0.20, 0.10]),
    ("connect",    [0.95, 0.90, 0.85, 0.80]),
    ("pumsb",      [0.95, 0.90, 0.85, 0.80]),
    ("retail",     [0.010, 0.005, 0.002, 0.001]),
    ("T10I4D100K", [0.020, 0.010, 0.005, 0.002]),
    ("accidents",  [0.80, 0.70, 0.60, 0.50]),
]

# Thí nghiệm 2 (scalability): giữ nguyên minsup, tăng dần số giao dịch.
const BENCH_SCALABILITY = [
    ("accidents",  0.60),
    ("T10I4D100K", 0.005),
]
const BENCH_FRACTIONS = [0.2, 0.4, 0.6, 0.8, 1.0]

const STATS_DIR = joinpath(ROOT, "results", "stats")
const FIGURES_DIR = joinpath(ROOT, "results", "figures")
const STATS_CSV = joinpath(STATS_DIR, "benchmark.csv")

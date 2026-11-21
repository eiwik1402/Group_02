# Đo thời gian, bộ nhớ và scalability của negFIN.
#
#   julia tests/test_benchmark.jl                 # mọi CSDL
#   julia tests/test_benchmark.jl chess mushrooms # chỉ một số CSDL
#   julia tests/test_benchmark.jl --compare       # so sánh bản cơ bản và tối ưu
#
# Các thí nghiệm, cấu hình trong tests/configs.jl:
#   minsup      : mỗi CSDL chạy ở nhiều mức minsup (BENCH_MINSUPS)
#   scalability : giữ nguyên minsup, lấy 20%..100% số giao dịch (BENCH_SCALABILITY, BENCH_FRACTIONS)
#   optimization: so sánh các phiên bản trên cùng dữ liệu và minsup (CONFIGS)
#
# Mỗi phép đo (CSDL, minsup, tỉ lệ giao dịch) chạy trong MỘT TIẾN TRÌNH Julia riêng,
# vì bộ nhớ đỉnh (Sys.maxrss) là mức cao nhất của cả tiến trình và không đặt lại được.
#
# Các số đo:
#   time_s          : thời gian nhỏ nhất khi khảo sát, trung vị khi so sánh (đã warm-up, không tính I/O)
#   gc_time_s       : thời gian GC trong lần chạy đó
#   alloc_mb        : tổng dung lượng cấp phát trong lần chạy đó (cộng dồn, không phải mức chiếm giữ)
#   baseline_rss_mb : bộ nhớ đỉnh của tiến trình ngay trước khi chạy thuật toán (Julia + CSDL đã nạp)
#   peak_rss_mb     : bộ nhớ đỉnh của tiến trình sau khi chạy xong
#
# Kết quả: results/stats/benchmark.csv (số liệu thô, dùng cho tests/plot_benchmark.jl)
#          results/benchmark_sweep.md (khảo sát minsup và scalability)
#          results/benchmark.md và results/stats/optimization.csv (so sánh tối ưu)

using Printf
using Random
include(joinpath(@__DIR__, "..", "src", "NegFIN.jl"))
using .NegFIN
include(joinpath(@__DIR__, "configs.jl"))

const REPEAT = 3
const COMPARISON_REPEAT = 5
const SAMPLE_SEED = 42
const MB = 2^20

# ----------------------------------------------------------------------------
# Tiến trình con: thực hiện đúng một phép đo rồi in một dòng "RESULT,..."
# ----------------------------------------------------------------------------

"""Lấy `fraction` số giao dịch. Các tỉ lệ dùng chung một hoán vị nên mẫu nhỏ nằm trong mẫu lớn."""
function sample_db(db, fraction::Real)
    fraction >= 1 && return db
    k = max(1, round(Int, fraction * length(db)))
    return db[sort!(randperm(MersenneTwister(SAMPLE_SEED), length(db))[1:k])]
end

pruning_only(db, minsup) = NegFIN.mine_negfin(db, minsup, nothing, NegFIN.NInfo[])

function worker(mine, name, minsup, fraction, comparison)
    mine([[1, 2, 3], [1, 2], [1, 3], [2, 3], [3]], 0.4)
    db = sample_db(read_spmf(dataset_path(name)), fraction)
    GC.gc()
    baseline = Sys.maxrss()

    repeats = comparison ? COMPARISON_REPEAT : REPEAT
    runs = map(1:repeats) do _
        GC.gc()
        @timed length(mine(db, minsup))
    end
    sort!(runs; by = run -> run.time)
    chosen = runs[comparison ? cld(repeats, 2) : 1]
    peak = Sys.maxrss()
    println(join(("RESULT", length(db), chosen.value, chosen.time, chosen.gctime,
                  chosen.bytes / MB, baseline / MB, peak / MB), ','))
end

if !isempty(ARGS) && ARGS[1] == "--worker"
    _, experiment, variant, name, minsup, fraction = ARGS
    miners = (basic = negfin_basic, pruning = pruning_only, optimized = negfin_optimized)
    worker(miners[Symbol(variant)], name, parse(Float64, minsup), parse(Float64, fraction),
           experiment == "optimization")
    exit(0)
end

# ----------------------------------------------------------------------------
# Tiến trình chính: gọi tiến trình con cho từng phép đo, ghi CSV và bảng tóm tắt
# ----------------------------------------------------------------------------

const COLUMNS = (:experiment, :dataset, :minsup, :fraction, :transactions, :variant, :itemsets,
                 :time_s, :gc_time_s, :alloc_mb, :baseline_rss_mb, :peak_rss_mb)

"""Đo một cấu hình trong tiến trình con, ghi ngay dòng kết quả ra CSV."""
function measure!(csv, experiment, name, minsup, fraction, variant = "basic")
    cmd = `$(Base.julia_cmd()) $(@__FILE__) --worker $experiment $variant $name $minsup $fraction`
    lines = split(read(cmd, String), '\n')
    i = findlast(startswith("RESULT,"), lines)
    i === nothing && error("không đo được $name minsup=$minsup fraction=$fraction")
    f = split(strip(lines[i]), ',')
    row = (; experiment, dataset = name, minsup, fraction,
           transactions = parse(Int, f[2]), variant, itemsets = parse(Int, f[3]),
           time_s = parse(Float64, f[4]), gc_time_s = parse(Float64, f[5]),
           alloc_mb = parse(Float64, f[6]), baseline_rss_mb = parse(Float64, f[7]),
           peak_rss_mb = parse(Float64, f[8]))
    println(csv, join((getfield(row, c) for c in COLUMNS), ','))
    flush(csv)
    @printf("%-12s %-9s %-10s minsup=%-6g |DB|=%-7d #itemset=%-8d %8.3f s   %8.1f MB\n",
            experiment, variant, name, minsup, row.transactions, row.itemsets, row.time_s, row.peak_rss_mb)
    return row
end

function compare_optimization()
    rows = String[]
    csv = IOBuffer()
    println(csv, join(COLUMNS, ','))
    for (name, minsup) in CONFIGS
        basic, pruning, optimized = map(("basic", "pruning", "optimized")) do variant
            measure!(csv, "optimization", name, minsup, 1.0, variant)
        end
        basic.itemsets == pruning.itemsets == optimized.itemsets || error("Số itemset khác nhau trên $name")
        speedup = basic.time_s / optimized.time_s
        alloc_saved = 100 * (1 - optimized.alloc_mb / basic.alloc_mb)
        push!(rows, @sprintf("| %s | %g | %d | %.2f | %.2f | %.2f | %.2fx | %.2f | %.2f | %.2f | %.1f%% |",
                            name, minsup, basic.itemsets,
                            1000 * basic.time_s, 1000 * pruning.time_s, 1000 * optimized.time_s, speedup,
                            basic.alloc_mb, pruning.alloc_mb, optimized.alloc_mb, alloc_saved))
    end
    report = """
    # Benchmark negFIN cơ bản và tối ưu

    Julia $(VERSION), $(Sys.CPU_NAME), $(Threads.nthreads()) luồng Julia. Mỗi phiên bản chạy trong một tiến trình riêng.
    Thời gian là trung vị của $COMPARISON_REPEAT lần chạy sau khi làm nóng, bỏ thời gian đọc và ghi file.
    Các cột cấp phát là tổng dung lượng cấp phát trong lần chạy có thời gian trung vị, tính bằng MiB.
    Phiên bản chỉ tỉa dùng vòng duyệt NegNodeset tối ưu. Phiên bản tối ưu còn tái sử dụng vùng nhớ khi dựng BMC-tree.
    Chạy lại bằng `julia --project=. tests/test_benchmark.jl --compare`. Số liệu theo cấu hình nằm ở `results/stats/optimization.csv`.

    | CSDL | minsup | Itemset | Cơ bản (ms) | Chỉ tỉa (ms) | Tối ưu (ms) | Tăng tốc | Cơ bản (MiB) | Chỉ tỉa (MiB) | Tối ưu (MiB) | Giảm cấp phát |
    |---|---|---|---|---|---|---|---|---|---|---|
    $(join(rows, '\n'))
    """
    mkpath(STATS_DIR)
    write(joinpath(STATS_DIR, "optimization.csv"), take!(csv))
    write(joinpath(ROOT, "results", "benchmark.md"), report)
    println("\nĐã ghi results/stats/optimization.csv và results/benchmark.md")
end

if !isempty(ARGS) && first(ARGS) == "--compare"
    length(ARGS) == 1 || error("Cách dùng: julia --project=. tests/test_benchmark.jl --compare")
    compare_optimization()
    exit(0)
end

md_row(key, r) = @sprintf("| %s | %s | %d | %.3f | %.3f | %.1f | %.1f |", r.dataset, key, r.itemsets,
                          r.time_s, r.gc_time_s, r.peak_rss_mb, r.alloc_mb)

keep(name) = isempty(ARGS) || name in ARGS

mkpath(STATS_DIR)
minsup_rows, scal_rows = String[], String[]
open(STATS_CSV, "w") do csv
    println(csv, join(COLUMNS, ','))

    for (name, minsups) in BENCH_MINSUPS
        keep(name) || continue
        for minsup in minsups
            r = measure!(csv, "minsup", name, minsup, 1.0)
            push!(minsup_rows, md_row(@sprintf("%g", minsup), r))
        end
    end

    for (name, minsup) in BENCH_SCALABILITY
        keep(name) || continue
        for fraction in BENCH_FRACTIONS
            r = measure!(csv, "scalability", name, minsup, fraction)
            push!(scal_rows, md_row(@sprintf("%d (%g%%)", r.transactions, 100 * fraction), r))
        end
    end
end

const TABLE_TAIL = "#itemset | Thời gian (s) | GC (s) | Bộ nhớ đỉnh (MB) | Cấp phát (MB) |\n|---|---|---|---|---|---|---|"

report = """
# Benchmark negFIN

Julia $(VERSION), $(Sys.CPU_NAME), $(Sys.CPU_THREADS) luồng. Thời gian là min của $REPEAT lần chạy.
"Bộ nhớ đỉnh" là mức cao nhất của cả tiến trình (gồm Julia và CSDL đã nạp), mỗi phép đo một tiến trình riêng.
"Cấp phát" là tổng dung lượng cấp phát cộng dồn trong một lần chạy.
Số liệu thô: `results/stats/benchmark.csv`.

## Theo minsup

| CSDL | minsup | $TABLE_TAIL
$(join(minsup_rows, '\n'))

## Scalability (giữ nguyên minsup, tăng số giao dịch)

| CSDL | Số giao dịch | $TABLE_TAIL
$(join(scal_rows, '\n'))
"""
write(joinpath(ROOT, "results", "benchmark_sweep.md"), report)
println("\nĐã ghi results/stats/benchmark.csv và results/benchmark_sweep.md")

# Đo thời gian, bộ nhớ và scalability của negFIN.
#
#   julia tests/test_benchmark.jl                 # mọi CSDL
#   julia tests/test_benchmark.jl chess mushrooms # chỉ một số CSDL
#
# Hai thí nghiệm, cấu hình trong tests/configs.jl:
#   minsup      : mỗi CSDL chạy ở nhiều mức minsup (BENCH_MINSUPS)
#   scalability : giữ nguyên minsup, lấy 20%..100% số giao dịch (BENCH_SCALABILITY, BENCH_FRACTIONS)
#
# Mỗi phép đo (CSDL, minsup, tỉ lệ giao dịch) chạy trong MỘT TIẾN TRÌNH Julia riêng,
# vì bộ nhớ đỉnh (Sys.maxrss) là mức cao nhất của cả tiến trình và không đặt lại được.
#
# Các số đo:
#   time_s          : thời gian nhỏ nhất của REPEAT lần chạy (đã warm-up, không tính đọc file)
#   gc_time_s       : thời gian GC trong lần chạy đó
#   alloc_mb        : tổng dung lượng cấp phát trong lần chạy đó (cộng dồn, không phải mức chiếm giữ)
#   baseline_rss_mb : bộ nhớ đỉnh của tiến trình ngay trước khi chạy thuật toán (Julia + CSDL đã nạp)
#   peak_rss_mb     : bộ nhớ đỉnh của tiến trình sau khi chạy xong
#
# Kết quả: results/stats/benchmark.csv (số liệu thô, dùng cho tests/plot_benchmark.jl)
#          results/benchmark.md        (bảng tóm tắt)

using Printf
using Random
include(joinpath(@__DIR__, "..", "src", "NegFIN.jl"))
using .NegFIN
include(joinpath(@__DIR__, "configs.jl"))

const REPEAT = 3
const SAMPLE_SEED = 42
const VARIANT = "basic"   # giá trị cột variant trong CSV; hiện chỉ có một phiên bản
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

function worker(name, minsup, fraction)
    negfin_basic([[1, 2, 3], [1, 2]], 0.5)             # warm-up: biên dịch trước
    db = sample_db(read_spmf(dataset_path(name)), fraction)
    GC.gc()
    baseline = Sys.maxrss()

    best = nothing
    for _ in 1:REPEAT
        GC.gc()
        s = @timed length(negfin_basic(db, minsup))
        (best === nothing || s.time < best.time) && (best = s)
    end
    peak = Sys.maxrss()
    println(join(("RESULT", length(db), best.value, best.time, best.gctime,
                  best.bytes / MB, baseline / MB, peak / MB), ','))
end

if !isempty(ARGS) && ARGS[1] == "--worker"
    worker(ARGS[2], parse(Float64, ARGS[3]), parse(Float64, ARGS[4]))
    exit(0)
end

# ----------------------------------------------------------------------------
# Tiến trình chính: gọi tiến trình con cho từng phép đo, ghi CSV và bảng tóm tắt
# ----------------------------------------------------------------------------

const COLUMNS = (:experiment, :dataset, :minsup, :fraction, :transactions, :variant, :itemsets,
                 :time_s, :gc_time_s, :alloc_mb, :baseline_rss_mb, :peak_rss_mb)

"""Đo một cấu hình trong tiến trình con, ghi ngay dòng kết quả ra CSV."""
function measure!(csv, experiment, name, minsup, fraction)
    cmd = `$(Base.julia_cmd()) $(@__FILE__) --worker $name $minsup $fraction`
    lines = split(read(cmd, String), '\n')
    i = findlast(startswith("RESULT,"), lines)
    i === nothing && error("không đo được $name minsup=$minsup fraction=$fraction")
    f = split(strip(lines[i]), ',')
    row = (; experiment, dataset = name, minsup, fraction,
           transactions = parse(Int, f[2]), variant = VARIANT, itemsets = parse(Int, f[3]),
           time_s = parse(Float64, f[4]), gc_time_s = parse(Float64, f[5]),
           alloc_mb = parse(Float64, f[6]), baseline_rss_mb = parse(Float64, f[7]),
           peak_rss_mb = parse(Float64, f[8]))
    println(csv, join((getfield(row, c) for c in COLUMNS), ','))
    flush(csv)
    @printf("%-11s %-10s minsup=%-6g |DB|=%-7d #itemset=%-8d %8.3f s   %8.1f MB\n",
            experiment, name, minsup, row.transactions, row.itemsets, row.time_s, row.peak_rss_mb)
    return row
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
write(joinpath(ROOT, "results", "benchmark.md"), report)
println("\nĐã ghi results/stats/benchmark.csv và results/benchmark.md")

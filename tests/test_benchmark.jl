# Chương 2: julia --project=. tests/test_benchmark.jl
# Chương 1: julia --project=. tests/test_benchmark.jl --compare
# Dùng --smoke để chạy thử hoặc truyền tên CSDL để chạy một phần Chương 2.

using Printf
using Random
include(joinpath(@__DIR__, "..", "src", "NegFIN.jl"))
using .NegFIN
include(joinpath(@__DIR__, "configs.jl"))

const COMPARISON_REPEAT = 5
const SAMPLE_SEED = 42
const MB = 2^20

# ----------------------------------------------------------------------------
# Tiến trình con: thực hiện đúng một phép đo rồi in một dòng "RESULT,..."
# ----------------------------------------------------------------------------

"""
Hoán vị ngẫu nhiên theo thuật toán `randperm!` của Julia 1.11 (Fisher–Yates, lấy mẫu loại bỏ 52 bit).
Julia 1.12 đổi thuật toán của `randperm`, nên cùng seed cho hoán vị khác. Cố định thuật toán ở đây
để dữ liệu lấy mẫu và dữ liệu tổng hợp giống nhau trên mọi phiên bản Julia.
"""
function stable_randperm(rng::MersenneTwister, n::Integer)
    a = Vector{Int}(undef, n)
    n == 0 && return a
    a[1] = 1
    mask = 3
    for i in 2:n
        j = 0
        while true
            x = rand(rng, Random.UInt52Raw()) & mask
            if x <= i - 1
                j = 1 + Int(x)
                break
            end
        end
        i != j && (a[i] = a[j])
        a[j] = i
        i == 1 + mask && (mask = 2mask + 1)
    end
    return a
end

"""Lấy `fraction` số giao dịch. Các tỉ lệ dùng chung một hoán vị nên mẫu nhỏ nằm trong mẫu lớn."""
function sample_db(db, fraction::Real)
    fraction >= 1 && return db
    k = max(1, round(Int, fraction * length(db)))
    return db[sort!(stable_randperm(MersenneTwister(SAMPLE_SEED), length(db))[1:k])]
end

pruning_only(db, minsup) = NegFIN.mine_negfin(db, minsup, nothing, NegFIN.NInfo[])

function worker(mine, name, minsup, fraction)
    mine([[1, 2, 3], [1, 2], [1, 3], [2, 3], [3]], 0.4)
    db = sample_db(read_spmf(dataset_path(name)), fraction)
    GC.gc()
    baseline = Sys.maxrss()

    runs = map(1:COMPARISON_REPEAT) do _
        GC.gc()
        @timed length(mine(db, minsup))
    end
    sort!(runs; by = run -> run.time)
    chosen = runs[cld(COMPARISON_REPEAT, 2)]
    peak = Sys.maxrss()
    println(join(("RESULT", length(db), chosen.value, chosen.time, chosen.gctime,
                  chosen.bytes / MB, baseline / MB, peak / MB), ','))
end

if !isempty(ARGS) && ARGS[1] == "--worker"
    _, _, variant, name, minsup, fraction = ARGS
    miners = (basic = negfin_basic, pruning = pruning_only, optimized = negfin_optimized, compact = negfin_compact)
    worker(miners[Symbol(variant)], name, parse(Float64, minsup), parse(Float64, fraction))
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
    write(joinpath(ROOT, "results", "optimization_benchmark.md"), report)
    println("\nĐã ghi results/stats/optimization.csv và results/optimization_benchmark.md")
end

if !isempty(ARGS) && first(ARGS) == "--compare"
    length(ARGS) == 1 || error("Cách dùng: julia --project=. tests/test_benchmark.jl --compare")
    compare_optimization()
    exit(0)
end

include(joinpath(@__DIR__, "chapter2_benchmark.jl"))

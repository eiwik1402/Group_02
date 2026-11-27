using Statistics
using SHA

const CHAPTER2_REPEAT = 5
const CHAPTER2_JULIA = `$(Base.julia_cmd()) --startup-file=no --threads=1 --project=$ROOT`
const CHAPTER2_PYTHON = get(ENV, "PYTHON", "python3")
const CHAPTER2_WARMUP = [[1, 2, 3], [1, 2], [1, 3], [2, 3], [3]]

function write_csv(path, rows)
    open(path, "w") do io
        println(io, join(propertynames(first(rows)), ','))
        for row in rows
            println(io, join((isnothing(value) ? "" : value for value in row), ','))
        end
    end
end

function record_runs!(rows, config, variant, itemsets, times, peaks = fill(nothing, length(times)))
    for (i, (elapsed, peak)) in enumerate(zip(times, peaks))
        push!(rows, (; config..., variant, run = i, itemsets, time_s = elapsed, peak_rss_mib = peak,
                     phase = "measure", order = nothing, used = 1, compile_s = nothing,
                     gc_s = nothing, minsup_count = nothing))
    end
    @printf("%-18s %-11s %-10s minsup=%-7g N=%-7d itemsets=%-7d %.3f s\n",
            config.experiment, config.dataset, variant, config.minsup, config.transactions, itemsets, median(times))
    flush(stdout)
end

# ----------------------------------------------------------------------------
# Bộ đếm khối lượng công việc: số nút BMC-tree, số ứng viên, số ứng viên bị tỉa sớm
# và số lượt đọc N-info trong vòng kiểm tra bitmap. Chạy đúng luồng của bản tối ưu,
# chỉ thay buffer ứng viên bằng một kiểu có đếm (multiple dispatch).
# ----------------------------------------------------------------------------

mutable struct CountingBuffer
    buffer::Vector{NegFIN.NInfo}
    candidates::Int
    pruned::Int
    reads::Int
end
CountingBuffer() = CountingBuffer(NegFIN.NInfo[], 0, 0, 0)

function NegFIN.candidate_loss(nodes, bit, present, max_loss, counter::CountingBuffer)
    buffer = counter.buffer
    empty!(buffer)
    counter.candidates += 1
    loss = 0
    for ni in nodes
        counter.reads += 1
        ni.bitmap[bit] == present || continue
        loss += ni.count
        if loss > max_loss
            counter.pruned += 1
            break
        end
        push!(buffer, ni)
    end
    return buffer, loss
end

function bmc_node_count(db, minsup)
    root, _, _ = NegFIN.construct_bmc_tree(db, min_support_count(length(db), minsup), Int[])
    total, stack = 0, collect(values(root.children))
    while !isempty(stack)
        node = pop!(stack)
        total += 1
        append!(stack, values(node.children))
    end
    return total
end

"""Trung vị và tứ phân vị của từng loại thời gian nội bộ; để trống khi không đo."""
function timing_columns(timings)
    columns = Pair{Symbol,Any}[]
    for name in (:julia_internal, :julia_mine, :spmf_internal)
        values = get(timings, name, nothing)
        push!(columns, Symbol(name, "_s") => values === nothing ? nothing : median(values))
        push!(columns, Symbol(name, "_q1_s") => values === nothing ? nothing : quantile(values, 0.25))
        push!(columns, Symbol(name, "_q3_s") => values === nothing ? nothing : quantile(values, 0.75))
    end
    return NamedTuple(columns)
end

"""
Một dòng của `benchmark_diagnostics.csv`: bộ đếm khối lượng công việc của bản tối ưu và,
với thực nghiệm minsup, thời gian nội bộ của Julia và SPMF.
"""
function record_work!(work, config, db, timings = (;))
    counter = CountingBuffer()
    itemsets = length(NegFIN.mine_negfin(db, config.minsup, Int[], counter))
    push!(work, (; config.experiment, config.dataset, config.minsup, config.fraction,
                 config.transactions, config.avg_length, itemsets,
                 frequent_items = length(first(NegFIN.frequent_item_order(db,
                     min_support_count(length(db), config.minsup)))),
                 bmc_nodes = bmc_node_count(db, config.minsup),
                 candidates = counter.candidates, pruned = counter.pruned, ninfo_reads = counter.reads,
                 timing_columns(timings)...))
    @printf("%-18s %-11s work       minsup=%-7g nodes=%-8d candidates=%-9d reads=%d\n",
            config.experiment, config.dataset, config.minsup, last(work).bmc_nodes,
            counter.candidates, counter.reads)
    flush(stdout)
end

function peak_worker(variant, name, minsup)
    mine = variant == "basic" ? negfin_basic : negfin_optimized
    mine(CHAPTER2_WARMUP, 0.4)
    db = read_spmf(dataset_path(name))
    GC.gc()
    itemsets = 0
    elapsed = @elapsed itemsets = length(mine(db, minsup))
    println(join((itemsets, elapsed, Sys.maxrss() / MB), ','))
end

if !isempty(ARGS) && first(ARGS) == "--peak-worker"
    _, variant, name, minsup = ARGS
    peak_worker(variant, name, parse(Float64, minsup))
    exit(0)
end

function compare_peak!(rows, config, repeats)
    for variant in ("basic", "optimized")
        times, peaks = Float64[], Float64[]
        itemsets = 0
        for _ in 1:repeats
            cmd = `$CHAPTER2_JULIA $(@__DIR__)/test_benchmark.jl --peak-worker $variant $(config.dataset) $(config.minsup)`
            output = split(strip(read(cmd, String)), ',')
            itemsets = parse(Int, output[1])
            push!(times, parse(Float64, output[2]))
            push!(peaks, parse(Float64, output[3]))
        end
        record_runs!(rows, config, variant, itemsets, times, peaks)
    end
end

function measure_mining(db, minsup, repeats)
    times = Float64[]
    itemsets = 0
    for _ in 1:repeats
        GC.gc()
        elapsed = @elapsed itemsets = length(negfin_optimized(db, minsup))
        push!(times, elapsed)
    end
    return itemsets, times
end

function measure_mining!(rows, config, db, repeats)
    itemsets, times = measure_mining(db, config.minsup, repeats)
    record_runs!(rows, config, "optimized", itemsets, times)
end

function data_profile(name, db, input)
    distinct = Set{Int}()
    for trx in db
        union!(distinct, trx)
    end
    checksum = open(io -> bytes2hex(sha256(io)), input)
    return (; dataset = name, transactions = length(db), items = length(distinct),
            avg_length = mean(length, db), sha256 = checksum)
end

function summarize_runs(rows)
    groups = Dict{Tuple,Vector{NamedTuple}}()
    order = Tuple[]
    for row in rows
        key = (row.experiment, row.dataset, row.minsup, row.fraction, row.avg_length, row.variant)
        if !haskey(groups, key)
            groups[key] = NamedTuple[]
            push!(order, key)
        end
        push!(groups[key], row)
    end
    return map(order) do key
        runs = groups[key]
        row = first(runs)
        times = Float64[run.time_s for run in runs]
        peaks = Float64[run.peak_rss_mib for run in runs if !isnothing(run.peak_rss_mib)]
        peak = isempty(peaks) ? nothing : median(peaks)
        peak_max = isempty(peaks) ? nothing : maximum(peaks)
        return (; row.experiment, row.dataset, row.minsup, row.fraction, row.transactions, row.avg_length,
                row.variant, row.itemsets, repetitions = length(runs), time_s = median(times),
                time_q1_s = quantile(times, 0.25), time_q3_s = quantile(times, 0.75),
                peak_rss_mib = peak, max_rss_mib = peak_max, time_statistic = "median", time_sd_s = nothing,
                minsup_count = nothing, support_sha256 = nothing, warmup_pairs = nothing,
                excluded_jit_pairs = nothing)
    end
end

function chapter2(args)
    smoke = args == ["--smoke"]
    scale_name, scale_minsup = BENCH_SCALABILITY
    allowed = [first.(BENCH_MINSUPS); scale_name]
    smoke || all(in(allowed), args) || error("Tên CSDL hợp lệ: $(join(allowed, ", ")); hoặc --smoke")
    selected = smoke ? ["retail", scale_name] : args
    keep(name) = isempty(selected) || name in selected

    repeats = smoke ? 1 : CHAPTER2_REPEAT
    results = joinpath(ROOT, "results")
    default_dir = results
    if smoke
        default_dir = joinpath(results, "smoke")
    elseif !isempty(args)
        default_dir = joinpath(results, "partial", join(sort(unique(args)), "+"))
    end
    directory = abspath(get(ENV, "NEGFIN_BENCHMARK_DIR", default_dir))
    rows, profiles, work = NamedTuple[], NamedTuple[], NamedTuple[]
    minsup_grid = String[]
    negfin_optimized(CHAPTER2_WARMUP, 0.4)
    for (name, minsups) in BENCH_MINSUPS
        keep(name) || continue
        input = dataset_path(name)
        db = read_spmf(input)
        profile = data_profile(name, db, input)
        push!(profiles, profile)
        center = minsups[cld(length(minsups), 2)]
        for minsup in (smoke ? [center] : minsups)
            push!(minsup_grid, join((name, minsup, Int(minsup == center)), ','))
            config = (; experiment = "minsup", dataset = name, minsup, fraction = 1.0,
                      profile.transactions, profile.avg_length)
            _, mine_times = measure_mining(db, minsup, repeats)
            record_work!(work, config, db, (; julia_mine = mine_times))
        end
        config = (; experiment = "peak_memory", dataset = name, minsup = center, fraction = 1.0,
                  profile.transactions, profile.avg_length)
        compare_peak!(rows, config, repeats)
    end

    if keep(scale_name)
        input = dataset_path(scale_name)
        base = read_spmf(input)
        push!(profiles, data_profile(scale_name, base, input))
        for fraction in (smoke ? BENCH_FRACTIONS[1:1] : BENCH_FRACTIONS)
            db = sample_db(base, fraction)
            config = (; experiment = "scalability", dataset = scale_name, minsup = scale_minsup, fraction,
                      transactions = length(db), avg_length = mean(length, db))
            measure_mining!(rows, config, db, repeats)
            record_work!(work, config, db)
        end
    end

    if isempty(args) || smoke
        for width in (smoke ? BENCH_LENGTHS[1:1] : BENCH_LENGTHS)
            # Giữ cùng hoán vị cho từng giao dịch ở tất cả chiều rộng.
            rng = MersenneTwister(SAMPLE_SEED)
            db = [sort!(stable_randperm(rng, SYNTHETIC_ITEMS)[1:width]) for _ in 1:SYNTHETIC_TRANSACTIONS]
            config = (; experiment = "transaction_length", dataset = "synthetic",
                      minsup = SYNTHETIC_MINSUP, fraction = 1.0,
                      transactions = length(db), avg_length = Float64(width))
            measure_mining!(rows, config, db, repeats)
            record_work!(work, config, db)
        end
    end

    cpu = first(Sys.cpu_info()).model
    host_os = Sys.iswindows() ? string(Sys.KERNEL, " ", Sys.ARCH) : readchomp(`uname -srm`)
    if Sys.isapple()
        host_os = "macOS " * readchomp(`sw_vers -productVersion`) * " (" * host_os * ")"
    end
    stats_dir = mkpath(joinpath(directory, "stats"))
    mktempdir(stats_dir) do staging
        write_csv(joinpath(staging, "benchmark_runs.csv"), rows)
        write_csv(joinpath(staging, "benchmark.csv"), summarize_runs(rows))
        write_csv(joinpath(staging, "benchmark_datasets.csv"), profiles)
        write_csv(joinpath(staging, "benchmark_diagnostics.csv"), work)
        write(joinpath(staging, "benchmark_correctness.csv"),
              "dataset,minsup,variant,spmf_itemsets,julia_itemsets,matched,wrong_support,missing,extra,precision,recall\n")
        write(joinpath(staging, "benchmark_environment.txt"), """
            RAM đỉnh, scalability và độ dài giao dịch
            CPU: $cpu
            RAM: $(round(Sys.total_memory() / 2^30; digits = 2)) GiB
            Hệ điều hành: $host_os
            Julia: $VERSION
            Số luồng Julia của tiến trình benchmark: $(Threads.nthreads())
            Tiến trình đo RAM đỉnh: 1 luồng
            Số lượt mỗi cấu hình: $repeats
            Seed lấy mẫu và tạo dữ liệu tổng hợp: $SAMPLE_SEED
            """)
        if !isempty(minsup_grid)
            script = joinpath(@__DIR__, "benchmark.py")
            julia = joinpath(Sys.BINDIR, Base.julia_exename())
            run(addenv(`$CHAPTER2_PYTHON $script $staging $minsup_grid`, "JULIA" => julia))
        end
        for path in readdir(staging; join = true)
            mv(path, joinpath(stats_dir, basename(path)); force = true)
        end
    end
    println("Đã ghi kết quả vào ", stats_dir)
end

chapter2(ARGS)

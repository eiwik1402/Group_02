using Statistics
using SHA

const CHAPTER2_REPEAT = 5
const CHAPTER2_JULIA = `$(Base.julia_cmd()) --startup-file=no --threads=1 --project=$ROOT`
const CHAPTER2_JAVA = get(ENV, "JAVA", "java")
const CHAPTER2_JAR = joinpath(ROOT, "spmf", "spmf.jar")
const CHAPTER2_MAIN = joinpath(ROOT, "main.jl")
const CHAPTER2_WARMUP = [[1, 2, 3], [1, 2], [1, 3], [2, 3], [3]]

function write_csv(path, rows)
    open(path, "w") do io
        println(io, join(propertynames(first(rows)), ','))
        for row in rows
            println(io, join((isnothing(value) ? "" : value for value in row), ','))
        end
    end
end

function record_output(reference, output, config, variant)
    wrong_support = count(k -> haskey(output, k) && output[k] != reference[k], keys(reference))
    missing = count(k -> !haskey(output, k), keys(reference))
    extra = count(k -> !haskey(reference, k), keys(output))
    matched = length(reference) - missing - wrong_support
    precision = isempty(output) ? 1.0 : matched / length(output)
    recall = isempty(reference) ? 1.0 : matched / length(reference)
    return (; config.dataset, config.minsup, variant, spmf_itemsets = length(reference),
            julia_itemsets = length(output), matched, wrong_support,
            missing, extra, precision, recall)
end

function record_runs!(rows, config, variant, itemsets, times, peaks = fill(nothing, length(times)))
    for (i, (elapsed, peak)) in enumerate(zip(times, peaks))
        push!(rows, (; config..., variant, run = i, itemsets, time_s = elapsed, peak_rss_mib = peak))
    end
    @printf("%-18s %-11s %-10s minsup=%-7g N=%-7d itemsets=%-7d %.3f s\n",
            config.experiment, config.dataset, variant, config.minsup, config.transactions, itemsets, median(times))
    flush(stdout)
end

function checked_output(path)
    result = read_spmf_output(path)
    entries = count(line -> !NegFIN.is_skipped_line(strip(line)), eachline(path))
    length(result) == entries || error("Kết quả có tập lặp: $path")
    return result
end

function compare_cli!(rows, correctness, dir, config, repeats, check_basic)
    input = relpath(dataset_path(config.dataset), ROOT)
    julia_out = joinpath(dir, "julia.txt")
    spmf_out = joinpath(dir, "spmf.txt")
    julia_cmd = Cmd(`$CHAPTER2_JULIA $CHAPTER2_MAIN --optimized $input $julia_out $(config.minsup)`; dir = ROOT)
    spmf_cmd = Cmd(`$CHAPTER2_JAVA -Xmx4g -XX:ActiveProcessorCount=1 -jar $CHAPTER2_JAR run NegFIN $input $spmf_out $(config.minsup)`; dir = ROOT)
    commands = (julia_cmd, spmf_cmd)
    outputs = (julia_out, spmf_out)
    times = (Float64[], Float64[])
    spmf_internal = Float64[]
    # Luân phiên thứ tự giữa hai chương trình. Mỗi lượt khởi động một tiến trình.
    for i in 1:repeats
        for index in (isodd(i) ? (1, 2) : (2, 1))
            rm(outputs[index]; force = true)
            log = IOBuffer()
            elapsed = @elapsed run(pipeline(commands[index]; stdout = log))
            isfile(outputs[index]) || error("Thiếu kết quả từ $(commands[index])")
            push!(times[index], elapsed)
            index == 2 && push!(spmf_internal, spmf_total_time(String(take!(log))))
        end
    end
    reference = checked_output(spmf_out)
    optimized = checked_output(julia_out)
    push!(correctness, record_output(reference, optimized, config, "optimized"))
    if check_basic
        raw = negfin_basic(read_spmf(dataset_path(config.dataset)), config.minsup)
        basic = to_dict(raw)
        length(raw) == length(basic) || error("Bản cơ bản sinh tập lặp trên $(config.dataset)")
        push!(correctness, record_output(reference, basic, config, "basic"))
    end
    record_runs!(rows, config, "optimized", length(optimized), times[1])
    record_runs!(rows, config, "spmf", length(reference), times[2])
    return measure_internal(config, dir, repeats, length(reference), spmf_internal)
end

"""
Thời gian nội bộ, không gồm khởi động JVM/Julia và JIT.
SPMF tự đo từ lúc đọc file tới lúc ghi xong (`spmf_internal`, lấy từ các lượt CLI),
nên `julia_internal` cũng gồm đọc + khai thác + ghi; `julia_mine` chỉ gồm hàm khai thác.
"""
function measure_internal(config, dir, repeats, spmf_itemsets, spmf_internal)
    julia_out = joinpath(dir, "julia_internal.txt")
    full, mine_only = Float64[], Float64[]
    itemsets = 0
    for _ in 1:repeats
        GC.gc()
        push!(full, @elapsed begin
            db = read_spmf(dataset_path(config.dataset))
            res = negfin_optimized(db, config.minsup)
            write_spmf(julia_out, res)
            itemsets = length(res)
        end)
        db = read_spmf(dataset_path(config.dataset))
        GC.gc()
        push!(mine_only, @elapsed negfin_optimized(db, config.minsup))
    end
    itemsets == spmf_itemsets || error("Số tập lệch SPMF trên $(config.dataset) minsup=$(config.minsup)")
    @printf("%-18s %-11s internal   minsup=%-7g julia=%.3f s  mine=%.3f s  spmf=%.3f s
",
            config.experiment, config.dataset, config.minsup,
            median(full), median(mine_only), median(spmf_internal))
    return (; julia_internal = full, julia_mine = mine_only, spmf_internal)
end

"""Đọc dòng "Total time ~ ... ms" mà SPMF in ra sau khi chạy, đổi sang giây."""
function spmf_total_time(log::AbstractString)
    m = match(r"Total time\s*~?\s*:?\s*([0-9]+(?:\.[0-9]+)?)\s*ms"i, log)
    m === nothing && error("Không tìm thấy \"Total time\" trong đầu ra SPMF:\n$log")
    return parse(Float64, m[1]) / 1000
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
        values = timings === nothing ? nothing : timings[name]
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
function record_work!(work, config, db, timings = nothing)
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

function measure_mining!(rows, config, db, repeats)
    times = Float64[]
    itemsets = 0
    for _ in 1:repeats
        GC.gc()
        elapsed = @elapsed itemsets = length(negfin_optimized(db, config.minsup))
        push!(times, elapsed)
    end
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
                peak_rss_mib = peak, max_rss_mib = peak_max)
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
    uses_spmf = any(keep(name) for (name, _) in BENCH_MINSUPS)
    java_version = "Java/SPMF: không dùng trong lần chạy này"
    spmf_sha = "không áp dụng"
    if uses_spmf
        java_version = strip(read(`$CHAPTER2_JAVA --version`, String))
        matched_version = match(r"^\S+\s+(\d+)", java_version)
        matched_version !== nothing && parse(Int, matched_version[1]) >= 25 ||
            error("Cần Java 25 trở lên để chạy SPMF. Có thể chỉ định đường dẫn qua biến JAVA.")
        spmf_sha = open(io -> bytes2hex(sha256(io)), CHAPTER2_JAR)
    end

    rows, correctness, profiles, work = NamedTuple[], NamedTuple[], NamedTuple[], NamedTuple[]
    negfin_optimized(CHAPTER2_WARMUP, 0.4)
    mktempdir() do dir
        for (name, minsups) in BENCH_MINSUPS
            keep(name) || continue
            input = dataset_path(name)
            db = read_spmf(input)
            profile = data_profile(name, db, input)
            push!(profiles, profile)
            center = minsups[cld(length(minsups), 2)]
            for minsup in (smoke ? [center] : minsups)
                config = (; experiment = "minsup", dataset = name, minsup, fraction = 1.0,
                          profile.transactions, profile.avg_length)
                timings = compare_cli!(rows, correctness, dir, config, repeats, minsup == center)
                record_work!(work, config, db, timings)
            end
            config = (; experiment = "peak_memory", dataset = name, minsup = center, fraction = 1.0,
                      profile.transactions, profile.avg_length)
            compare_peak!(rows, config, repeats)
        end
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

    stats_dir = mkpath(joinpath(directory, "stats"))
    write_csv(joinpath(stats_dir, "benchmark_runs.csv"), rows)
    write_csv(joinpath(stats_dir, "benchmark.csv"), summarize_runs(rows))
    write_csv(joinpath(stats_dir, "benchmark_datasets.csv"), profiles)
    isempty(work) || write_csv(joinpath(stats_dir, "benchmark_diagnostics.csv"), work)
    if !isempty(correctness)
        write_csv(joinpath(stats_dir, "benchmark_correctness.csv"), correctness)
    end
    cpu = first(Sys.cpu_info()).model
    host_os = Sys.iswindows() ? string(Sys.KERNEL, " ", Sys.ARCH) : readchomp(`uname -srm`)
    if Sys.isapple()
        host_os = "macOS " * readchomp(`sw_vers -productVersion`) * " (" * host_os * ")"
    end
    write(joinpath(stats_dir, "benchmark_environment.txt"), """
        CPU: $cpu
        RAM: $(round(Sys.total_memory() / 2^30; digits = 2)) GiB
        Hệ điều hành: $host_os
        Julia: $VERSION
        Số luồng Julia của tiến trình benchmark: $(Threads.nthreads())
        Tiến trình Julia CLI và RAM đỉnh: 1 luồng
        Java CLI: -Xmx4g -XX:ActiveProcessorCount=1
        $java_version
        SHA-256 của SPMF: $spmf_sha
        Số lượt mỗi cấu hình: $repeats
        Seed lấy mẫu và tạo dữ liệu tổng hợp: $SAMPLE_SEED
        """)
    println("Đã ghi kết quả vào ", stats_dir)
    mismatches = filter(row -> row.missing + row.extra + row.wrong_support != 0, correctness)
    isempty(mismatches) || error("Có $(length(mismatches)) cấu hình lệch SPMF. Xem benchmark_correctness.csv.")
end

chapter2(ARGS)

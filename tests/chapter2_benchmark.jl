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
                peak_rss_mib = peak, max_rss_mib = peak_max, time_statistic = "median", time_sd_s = nothing,
                minsup_count = nothing, support_sha256 = nothing, warmup_pairs = nothing,
                excluded_jit_pairs = nothing)
    end
end

function chapter2(args)
    smoke = args == ["--smoke"]
    scale_name, scale_minsup = BENCH_SCALABILITY
    allowed = [first.(BENCH_MINSUPS); scale_name]
    smoke || all(in(allowed), args) || error("Valid dataset names: $(join(allowed, ", ")); or --smoke")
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
    rows, profiles = NamedTuple[], NamedTuple[]
    minsup_grid = String[]
    negfin_optimized(CHAPTER2_WARMUP, 0.4)
    for (name, minsups) in BENCH_MINSUPS
        keep(name) || continue
        input = dataset_path(name)
        profile = data_profile(name, read_spmf(input), input)
        push!(profiles, profile)
        center = minsups[cld(length(minsups), 2)]
        for minsup in (smoke ? [center] : minsups)
            push!(minsup_grid, join((name, minsup, Int(minsup == center)), ','))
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
        end
    end

    if isempty(args) || smoke
        for width in (smoke ? BENCH_LENGTHS[1:1] : BENCH_LENGTHS)
            # Keep the same permutation for each transaction at every width.
            rng = MersenneTwister(SAMPLE_SEED)
            db = [sort!(randperm(rng, SYNTHETIC_ITEMS)[1:width]) for _ in 1:SYNTHETIC_TRANSACTIONS]
            config = (; experiment = "transaction_length", dataset = "synthetic",
                      minsup = SYNTHETIC_MINSUP, fraction = 1.0,
                      transactions = length(db), avg_length = Float64(width))
            measure_mining!(rows, config, db, repeats)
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
        write(joinpath(staging, "benchmark_correctness.csv"),
              "dataset,minsup,variant,spmf_itemsets,julia_itemsets,matched,wrong_support,missing,extra,precision,recall\n")
        write(joinpath(staging, "benchmark_environment.txt"), """
            Peak RAM, scalability and transaction length
            CPU: $cpu
            RAM: $(round(Sys.total_memory() / 2^30; digits = 2)) GiB
            Operating system: $host_os
            Julia: $VERSION
            Julia threads of the benchmark process: $(Threads.nthreads())
            Peak RAM measurement process: 1 thread
            Runs per configuration: $repeats
            Seed for sampling and synthetic data: $SAMPLE_SEED
            """)
        if !isempty(minsup_grid)
            script = joinpath(@__DIR__, "benchmark.py")
            julia = joinpath(Sys.BINDIR, Base.julia_exename())
            options = smoke ? ["--smoke"] : String[]
            run(addenv(`$CHAPTER2_PYTHON $script $options $staging $minsup_grid`, "JULIA" => julia))
        end
        for path in readdir(staging; join = true)
            mv(path, joinpath(stats_dir, basename(path)); force = true)
        end
    end
    println("Results written to ", stats_dir)
end

chapter2(ARGS)

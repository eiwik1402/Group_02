# Chapter 2: julia --project=. tests/test_benchmark.jl
# Chapter 1: julia --project=. tests/test_benchmark.jl --compare
# Use --smoke for a trial run, or pass dataset names to run part of Chapter 2.

using Printf
using Random
include(joinpath(@__DIR__, "..", "src", "NegFIN.jl"))
using .NegFIN
include(joinpath(@__DIR__, "configs.jl"))

const COMPARISON_REPEAT = 5
const SAMPLE_SEED = 42
const MB = 2^20

# ----------------------------------------------------------------------------
# Child process: perform exactly one measurement, then print one "RESULT,..." line
# ----------------------------------------------------------------------------

"""Take `fraction` of the transactions. All fractions share one permutation, so smaller samples are contained in larger ones."""
function sample_db(db, fraction::Real)
    fraction >= 1 && return db
    k = max(1, round(Int, fraction * length(db)))
    return db[sort!(randperm(MersenneTwister(SAMPLE_SEED), length(db))[1:k])]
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
# Main process: spawn a child process for each measurement, write the CSV and the summary table
# ----------------------------------------------------------------------------

const COLUMNS = (:experiment, :dataset, :minsup, :fraction, :transactions, :variant, :itemsets,
                 :time_s, :gc_time_s, :alloc_mb, :baseline_rss_mb, :peak_rss_mb)

"""Measure one configuration in a child process and immediately write the result row to the CSV."""
function measure!(csv, experiment, name, minsup, fraction, variant = "basic")
    cmd = `$(Base.julia_cmd()) $(@__FILE__) --worker $experiment $variant $name $minsup $fraction`
    lines = split(read(cmd, String), '\n')
    i = findlast(startswith("RESULT,"), lines)
    i === nothing && error("could not measure $name minsup=$minsup fraction=$fraction")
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
        basic.itemsets == pruning.itemsets == optimized.itemsets || error("Itemset counts differ on $name")
        speedup = basic.time_s / optimized.time_s
        alloc_saved = 100 * (1 - optimized.alloc_mb / basic.alloc_mb)
        push!(rows, @sprintf("| %s | %g | %d | %.2f | %.2f | %.2f | %.2fx | %.2f | %.2f | %.2f | %.1f%% |",
                            name, minsup, basic.itemsets,
                            1000 * basic.time_s, 1000 * pruning.time_s, 1000 * optimized.time_s, speedup,
                            basic.alloc_mb, pruning.alloc_mb, optimized.alloc_mb, alloc_saved))
    end
    report = """
    # Basic vs optimized negFIN benchmark

    Julia $(VERSION), $(Sys.CPU_NAME), $(Threads.nthreads()) Julia thread(s). Each version runs in its own process.
    Time is the median of $COMPARISON_REPEAT runs after warm-up, excluding file reading and writing.
    The allocation columns are the total allocated in the median-time run, in MiB.
    The pruning-only version uses the optimized NegNodeset loop. The optimized version also reuses memory when building the BMC-tree.
    Rerun with `julia --project=. tests/test_benchmark.jl --compare`. Per-configuration numbers are in `results/stats/optimization.csv`.

    | Dataset | minsup | Itemsets | Basic (ms) | Pruning only (ms) | Optimized (ms) | Speedup | Basic (MiB) | Pruning only (MiB) | Optimized (MiB) | Allocation saved |
    |---|---|---|---|---|---|---|---|---|---|---|
    $(join(rows, '\n'))
    """
    mkpath(STATS_DIR)
    write(joinpath(STATS_DIR, "optimization.csv"), take!(csv))
    write(joinpath(ROOT, "results", "optimization_benchmark.md"), report)
    println("\nWrote results/stats/optimization.csv and results/optimization_benchmark.md")
end

if !isempty(ARGS) && first(ARGS) == "--compare"
    length(ARGS) == 1 || error("Usage: julia --project=. tests/test_benchmark.jl --compare")
    compare_optimization()
    exit(0)
end

include(joinpath(@__DIR__, "chapter2_benchmark.jl"))

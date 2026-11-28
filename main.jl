# Run negFIN from the command line, with input/output in SPMF format.
#
#   julia main.jl [--optimized|--compact] <input.txt> <output.txt> <minsup>
#
#   minsup : ratio "0.4" or percentage "40%"

# Load the package from this repo, even when called directly without --project.
pushfirst!(LOAD_PATH, @__DIR__)
using NegFIN
using Printf

const USAGE = """
Usage: julia main.jl [--optimized|--compact] <input.txt> <output.txt> <minsup>
  e.g.: julia main.jl --optimized data/benchmark/chess.txt out.txt 80%
"""

function write_compact(io::IO, db, minsup)
    return negfin_compact(db, minsup) do items, support
        NegFIN.write_sorted_itemset(io, sort!(items), support)
    end
end

function write_compact(output, db, minsup)
    path = abspath(output)
    if islink(path) || (ispath(path) && !isfile(path))
        return open(io -> write_compact(io, db, minsup), path, "w")
    end
    return mktemp(dirname(path)) do temporary, io
        count = write_compact(io, db, minsup)
        close(io)
        # Same folder, so the target file can be replaced with a single rename.
        Base.Filesystem.rename(temporary, path)
        count
    end
end

function main(args)
    flag = isempty(args) ? "" : first(args)
    optimized = flag == "--optimized"
    compact = flag == "--compact"
    if startswith(flag, "-") && !optimized && !compact
        println(stderr, "Invalid flag: ", flag)
        print(stderr, USAGE)
        return 1
    end
    positional = optimized || compact ? args[2:end] : args
    if length(positional) != 3
        print(stderr, USAGE)
        return 1
    end
    input, output, minsup_str = positional
    minsup = try
        parse_minsup(minsup_str)
    catch err
        err isa ArgumentError || rethrow()
        showerror(stderr, err)
        println(stderr)
        return 1
    end
    mine = optimized ? negfin_optimized : negfin_basic

    db = read_spmf(input)
    stats = @timed if compact
        write_compact(output, db, minsup)
    else
        res = mine(db, minsup)
        write_spmf(output, res)
        length(res)
    end

    variant = compact ? " (compact)" : optimized ? " (optimized)" : ""
    @printf("Algorithm         : negFIN%s\n", variant)
    @printf("Transactions      : %d\n", length(db))
    @printf("minsup            : %s (≥ %d transactions)\n", minsup_str, min_support_count(length(db), minsup))
    @printf("Frequent itemsets : %d\n", stats.value)
    @printf("Time              : %.3f s\n", stats.time)
    @printf("Memory allocated  : %.2f MB\n", stats.bytes / 2^20)
    return 0
end

exit(main(ARGS))

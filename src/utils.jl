# ============================================================================
# Reading / writing in SPMF format
#   Input : one transaction per line, items (integers) separated by spaces.
#           Empty lines and lines starting with '#', '%', '@' are skipped (as in SPMF).
#   Output: one itemset per line: "1 3 5 #SUP: 42"
# ============================================================================

is_skipped_line(s::AbstractString) = isempty(s) || first(s) in ('#', '%', '@')

"""Read a transaction database in SPMF format."""
function read_spmf(path::AbstractString)
    db = Vector{Vector{Int}}()
    for line in eachline(path)
        s = strip(line)
        is_skipped_line(s) && continue
        push!(db, [parse(Int, tok) for tok in split(s)])
    end
    return db
end

invalid_minsup_type(minsup) =
    ArgumentError("minsup must be a Float64, got $(typeof(minsup))")

"""
Absolute support threshold for a Float64 minsup in (0, 1].
Itemset P is frequent ⇔ support(P) ≥ this value.
"""
function min_support_count(ntrans::Integer, minsup::Float64)
    0.0 < minsup <= 1.0 || throw(ArgumentError("minsup must be in (0, 1], got: $minsup"))
    ntrans >= 0 || throw(ArgumentError("the number of transactions must be non-negative, got: $ntrans"))
    low, high = 1, max(1, ntrans)
    minsup == 1.0 && return high
    while low < high
        mid = low + (high - low) ÷ 2
        # Compare two Float64 ratios to keep itemsets exactly at the threshold, e.g. 7/100 ≥ 0.07.
        if Float64(mid // ntrans) >= minsup
            high = mid
        else
            low = mid + 1
        end
    end
    return low
end

min_support_count(ntrans::Integer, minsup) = throw(invalid_minsup_type(minsup))

"""Parse minsup given as "0.4" or "40%" into a Float64."""
function parse_minsup(s::AbstractString)
    value = strip(s)
    if endswith(value, "%")
        percentage = strip(chop(value))
        decimal = match(r"^([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))(?:[eE]([+-]?[0-9]+))?$", percentage)
        v = if decimal === nothing
            number = tryparse(Float64, percentage)
            number === nothing ? nothing : number / 100
        else
            # Shift the exponent before converting to Float64 so rounding happens only once.
            exponent = decimal[2] === nothing ? 0 : parse(BigInt, decimal[2])
            tryparse(Float64, string(decimal[1], 'e', exponent - 2))
        end
    else
        v = tryparse(Float64, value)
    end
    if v === nothing || !(0.0 < v <= 1.0)
        throw(ArgumentError("minsup must be a ratio in (0, 1] or a percentage in (0%, 100%], got: $(repr(s))"))
    end
    return v
end

"""Write one itemset in SPMF format (items in ascending order)."""
write_itemset(io::IO, items, support::Integer) = write_sorted_itemset(io, sort(items), support)

function write_sorted_itemset(io::IO, items, support::Integer)
    join(io, items, ' ')
    print(io, " #SUP: ", support, '\n')
end

"""Write all results to a file / IO in SPMF format."""
function write_spmf(io::IO, results)
    for (items, sup) in results
        write_itemset(io, items, sup)
    end
end
# Results returned by the miners share one sort buffer when written.
function write_spmf(io::IO, results::AbstractVector{Tuple{Vector{T},Int}}) where {T}
    sorted = T[]
    for (items, support) in results
        resize!(sorted, length(items))
        copyto!(sorted, items)
        write_sorted_itemset(io, sort!(sorted), support)
    end
end

write_spmf(path::AbstractString, results) = open(io -> write_spmf(io, results), path, "w")

"""
Read an SPMF result file into Dict(sorted itemset => support).
Used for comparison, so item order and line order do not matter.
"""
function read_spmf_output(path::AbstractString)
    out = Dict{Vector{Int},Int}()
    for line in eachline(path)
        s = strip(line)
        is_skipped_line(s) && continue      # newer SPMF versions have headers "@FILETYPE=...", "@SOURCE=..."
        lhs, rhs = split(s, "#SUP:")
        out[sort!([parse(Int, t) for t in split(lhs)])] = parse(Int, strip(rhs))
    end
    return out
end

"""Normalise in-memory results into the same Dict form for comparison."""
to_dict(results) = Dict(sort(collect(items)) => sup for (items, sup) in results)

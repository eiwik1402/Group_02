"""
    NegFIN

Implementation of the negFIN algorithm (Aryabarzan et al., 2018) for frequent itemset mining.

- `negfin_basic` : implementation that closely follows the paper's pseudo-code.
- `negfin_optimized` : version that reuses memory and prunes NegNodesets early.
- `negfin_compact` : version that uses a shared bitmap and generates frequent itemsets on demand.
- `read_spmf`, `write_spmf`, `read_spmf_output`: I/O in SPMF format.
"""
module NegFIN

export negfin_basic, negfin_optimized, negfin_compact,
       read_spmf, write_spmf, read_spmf_output, to_dict, min_support_count, parse_minsup

include("utils.jl")
include("structures.jl")
include(joinpath("algorithm", "negfin.jl"))
include(joinpath("algorithm", "negfin_optimized.jl"))
include(joinpath("algorithm", "negfin_compact.jl"))

# Precompile only when building the package cache. The peak RSS benchmark loads the code
# with include and warms up only the version being measured.
if ccall(:jl_generating_output, Cint, ()) == 1
    precompile(parse_minsup, (String,))
    precompile(min_support_count, (Int, Float64))
    precompile(read_spmf, (String,))
    precompile(write_spmf, (String, Vector{Tuple{Vector{Int},Int}}))
    precompile(negfin_basic, (Vector{Vector{Int}}, Float64))
    precompile(negfin_optimized, (Vector{Vector{Int}}, Float64))
    precompile(negfin_compact, (Vector{Vector{Int}}, Float64))
end

end # module

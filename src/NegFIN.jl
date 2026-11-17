"""
    NegFIN

Cài đặt thuật toán negFIN (Aryabarzan và cộng sự, 2018) khai thác tập phổ biến.

- `negfin_basic` : bản cài đặt bám sát pseudo-code của bài báo.
- `read_spmf`, `write_spmf`, `read_spmf_output`: I/O theo định dạng SPMF.
"""
module NegFIN

export negfin_basic,
       read_spmf, write_spmf, read_spmf_output, to_dict, min_support_count, parse_minsup

include("utils.jl")
include("structures.jl")
include(joinpath("algorithm", "negfin.jl"))

end # module

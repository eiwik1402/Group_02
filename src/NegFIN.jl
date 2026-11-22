"""
    NegFIN

Cài đặt thuật toán negFIN (Aryabarzan và cộng sự, 2018) khai thác tập phổ biến.

- `negfin_basic` : bản cài đặt bám sát pseudo-code của bài báo.
- `negfin_optimized` : bản tái sử dụng vùng nhớ và tỉa sớm NegNodeset.
- `negfin_compact` : bản dùng bitmap chung và sinh tập phổ biến theo nhu cầu.
- `read_spmf`, `write_spmf`, `read_spmf_output`: I/O theo định dạng SPMF.
"""
module NegFIN

export negfin_basic, negfin_optimized, negfin_compact,
       read_spmf, write_spmf, read_spmf_output, to_dict, min_support_count, parse_minsup

include("utils.jl")
include("structures.jl")
include(joinpath("algorithm", "negfin.jl"))
include(joinpath("algorithm", "negfin_optimized.jl"))
include(joinpath("algorithm", "negfin_compact.jl"))

end # module

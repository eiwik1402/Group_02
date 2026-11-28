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

# Chỉ biên dịch trước khi tạo cache package. Benchmark peak RSS nạp mã
# bằng include và chỉ làm nóng phiên bản đang được đo.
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

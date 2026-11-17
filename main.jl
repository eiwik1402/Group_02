# Chạy negFIN từ dòng lệnh, input/output theo định dạng SPMF.
#
#   julia main.jl <input.txt> <output.txt> <minsup>
#
#   minsup : tỉ lệ "0.4" hoặc phần trăm "40%"

include(joinpath(@__DIR__, "src", "NegFIN.jl"))
using .NegFIN
using Printf

const USAGE = """
Cách dùng: julia main.jl <input.txt> <output.txt> <minsup>
  vd: julia main.jl data/benchmark/chess.txt out.txt 80%
"""

function main(args)
    if length(args) != 3
        print(stderr, USAGE)
        return 1
    end
    input, output, minsup_str = args
    minsup = parse_minsup(minsup_str)

    db = read_spmf(input)
    stats = @timed begin
        res = negfin_basic(db, minsup)
        write_spmf(output, res)
        length(res)
    end

    @printf("Thuật toán      : negFIN\n")
    @printf("Số giao dịch    : %d\n", length(db))
    @printf("minsup          : %s (≥ %d giao dịch)\n", minsup_str, min_support_count(length(db), minsup))
    @printf("Số tập phổ biến : %d\n", stats.value)
    @printf("Thời gian       : %.3f s\n", stats.time)
    @printf("Bộ nhớ cấp phát : %.2f MB\n", stats.bytes / 2^20)
    return 0
end

exit(main(ARGS))

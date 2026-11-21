# Chạy negFIN từ dòng lệnh, input/output theo định dạng SPMF.
#
#   julia main.jl [--optimized] <input.txt> <output.txt> <minsup>
#
#   minsup : tỉ lệ "0.4" hoặc phần trăm "40%"

include(joinpath(@__DIR__, "src", "NegFIN.jl"))
using .NegFIN
using Printf

const USAGE = """
Cách dùng: julia main.jl [--optimized] <input.txt> <output.txt> <minsup>
  vd: julia main.jl --optimized data/benchmark/chess.txt out.txt 80%
"""

function main(args)
    optimized = !isempty(args) && first(args) == "--optimized"
    positional = optimized ? args[2:end] : args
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
    stats = @timed begin
        res = mine(db, minsup)
        write_spmf(output, res)
        length(res)
    end

    @printf("Thuật toán      : negFIN%s\n", optimized ? " (tối ưu)" : "")
    @printf("Số giao dịch    : %d\n", length(db))
    @printf("minsup          : %s (≥ %d giao dịch)\n", minsup_str, min_support_count(length(db), minsup))
    @printf("Số tập phổ biến : %d\n", stats.value)
    @printf("Thời gian       : %.3f s\n", stats.time)
    @printf("Bộ nhớ cấp phát : %.2f MB\n", stats.bytes / 2^20)
    return 0
end

exit(main(ARGS))

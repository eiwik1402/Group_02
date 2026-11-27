using NegFIN
using Printf

function run_once(input, output, minsup)
    db = read_spmf(input)
    results = negfin_optimized(db, minsup)
    write_spmf(output, results)
    return length(results), length(db)
end

function serve(input, output, minsup)
    for command in eachline(stdin)
        command == "RUN" || error("Lệnh worker không hợp lệ: $command")
        measurement = @timed run_once(input, output, minsup)
        itemsets, transactions = measurement.value
        threshold = min_support_count(transactions, minsup)
        @printf("RESULT,%.9f,%.9f,%.9f,%d,%d\n",
                measurement.time, measurement.compile_time, measurement.gctime, itemsets, threshold)
        flush(stdout)
    end
end

VERSION >= v"1.11" || error("Cần Julia 1.11+ để ghi bộ đếm JIT.")
Threads.nthreads() == 1 || error("Cần chạy Julia với --threads=1.")
serve(ARGS[1], ARGS[2], parse_minsup(ARGS[3]))

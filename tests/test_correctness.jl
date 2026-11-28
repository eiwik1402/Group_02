# Automated unit tests for negFIN.
#
#   julia tests/test_correctness.jl
#
# Covers:
#  1. The example from the paper (Table 1).
#  2. Comparison with brute force on many small random databases.
#  3. Edge cases.
#  4. SPMF format I/O and command-line arguments.
#  5. Comparison with SPMF (if tests/spmf_reference/ was generated with tests/make_spmf_reference.jl);
#     the match rates are reported in results/spmf_comparison.md.

using Test, Random, Printf
include(joinpath(@__DIR__, "..", "src", "NegFIN.jl"))
using .NegFIN
include(joinpath(@__DIR__, "configs.jl"))

"""Brute-force reference: enumerate every subset of the item set (only for small databases)."""
function brute_force(db::AbstractVector{<:AbstractVector{T}}, minsup::Float64) where {T}
    items = sort!(unique(reduce(vcat, db; init = T[])))
    sets = [Set(tx) for tx in db]
    out = Dict{Vector{T},Int}()
    for mask in 1:(2^length(items) - 1)
        P = [items[b] for b in 1:length(items) if (mask >> (b - 1)) & 1 == 1]
        sup = count(s -> all(in(s), P), sets)
        sup / length(db) >= minsup && (out[P] = sup)
    end
    return out
end

random_db(rng, ntrans, nitems, maxlen) =
    [rand(rng, 1:nitems, rand(rng, 1:maxlen)) for _ in 1:ntrans]

# Table 1 example from the paper: a=1, b=2, c=3, d=4, e=5, f=6, g=7, h=8, i=9
const PAPER_DB = [[5, 2, 7, 4], [3, 5, 2, 1], [3, 2, 1, 9], [1, 4, 8], [1, 4, 3, 2, 6]]
const MINERS = (("Basic", negfin_basic), ("Optimized", negfin_optimized), ("Compact", negfin_compact))

@testset "negFIN" begin

    @testset "Paper example (minsup = 0.4)" begin
        expected = Dict([1] => 4, [2] => 4, [3] => 3, [4] => 3, [5] => 2,
                        [1, 2] => 3, [1, 3] => 3, [1, 4] => 2, [2, 3] => 3,
                        [2, 4] => 2, [2, 5] => 2, [1, 2, 3] => 3)
        for (_, mine) in MINERS
            @test to_dict(mine(PAPER_DB, 0.4)) == expected
        end
        @test read_spmf(joinpath(ROOT, "data", "toy", "paper_example.txt")) == PAPER_DB
    end

    @testset "Toy database contextPasquier99 (SPMF example, minsup = 0.4)" begin
        db = read_spmf(joinpath(ROOT, "data", "toy", "contextPasquier99.txt"))
        @test to_dict(negfin_basic(db, 0.4)) == brute_force(db, 0.4)
        @test length(negfin_basic(db, 0.4)) == 15
    end

    @testset "Brute-force comparison on random databases" begin
        rng = MersenneTwister(2026)
        for trial in 1:200
            db = random_db(rng, rand(rng, 1:40), rand(rng, 1:12), 8)
            minsup = rand(rng, (0.05, 0.1, 0.2, 0.3, 0.5, 0.8, 1.0))
            ref = brute_force(db, minsup)
            basic = negfin_basic(db, minsup)
            @test length(basic) == length(ref)
            @test to_dict(basic) == ref
            @test negfin_optimized(db, minsup) == basic
            @test negfin_compact(db, minsup) == basic
        end
    end

    @testset "Edge cases ($label)" for (label, mine) in MINERS
        @test isempty(mine(Vector{Int}[], 0.5))
        @test isempty(mine([[1, 2], [3, 4]], 1.0))                # no item has enough support
        @test to_dict(mine([[1, 2, 3]], 1.0)) ==                   # 1 transaction → every subset
              Dict([1] => 1, [2] => 1, [3] => 1, [1, 2] => 1, [1, 3] => 1, [2, 3] => 1, [1, 2, 3] => 1)
        @test to_dict(mine([[1, 1, 2], [2, 2]], 0.5)) ==           # repeated items in a transaction
              Dict([1] => 1, [2] => 2, [1, 2] => 1)
        # All transactions identical → every item is equivalent (promotion branch)
        db = fill(collect(1:10), 5)
        @test length(mine(db, 0.5)) == 2^10 - 1
        # More than 64 items → multi-word bitmap
        rng = MersenneTwister(7)
        db = [rand(rng, 1:150, 40) for _ in 1:60]
        res = mine(db, 0.15)
        @test !isempty(res)
        @test all(count(tx -> issubset(P, tx), db) == sup for (P, sup) in res)   # support recounted directly
    end

    @testset "Compact emits in order with promotion at several levels" begin
        db = [["a", "b", "c", "d"], ["a", "b", "c", "d"], ["a", "b"], ["a", "b"],
              ["b"], ["c", "d"], ["c", "d"], ["d"]]
        streamed = Tuple{Vector{String},Int}[]
        n = negfin_compact(db, 0.25) do items, support
            push!(streamed, (copy(items), support))
        end
        @test streamed == negfin_basic(db, 0.25)
        @test to_dict(streamed) == brute_force(db, 0.25)
        @test n == length(streamed)
        @test negfin_compact(db, 0.25) == streamed
        @test_throws ArgumentError negfin_compact(identity, db, 25)
    end

    @testset "Pruning around the support threshold" begin
        db = [[1, 2, 3, 4], [1, 2, 3], [1, 2, 4], [1, 3, 4], [2, 3, 4]]
        result = negfin_optimized(db, 0.6)
        # Pairs have support exactly at the threshold (3), triples below it (2).
        @test to_dict(result) == brute_force(db, 0.6)
        @test length(result) == 10
    end

    @testset "Itemsets exactly at the minsup threshold" begin
        db = vcat(fill([1], 7), fill([2], 6), fill([3], 87))
        expected = Dict([1] => 7, [3] => 87)
        higher_threshold = nextfloat(0.07)
        @test min_support_count(100, 0.07) == 7
        @test min_support_count(100, higher_threshold) == 8
        @test min_support_count(10_000, parse_minsup("0.07%")) == 7
        @test parse_minsup("7e-2%") == 0.0007
        @test brute_force(db, 0.07) == expected

        for (_, mine) in MINERS
            @test to_dict(mine(db, 0.07)) == expected
            @test to_dict(mine(db, higher_threshold)) == Dict([3] => 87)
        end

        mktempdir() do dir
            input = joinpath(dir, "in.txt")
            output = joinpath(dir, "out.txt")
            write(input, join(only.(db), '\n'))
            julia = Base.julia_cmd()
            main = joinpath(ROOT, "main.jl")
            run(pipeline(`$julia $main $input $output 7%`; stdout = devnull))
            @test read_spmf_output(output) == expected
        end
    end

    @testset "Invalid minsup" begin
        for minsup in (0.0, -0.1, 1.5, NaN, Inf, -Inf, 0.07f0, Float16(0.07), 7//100, 1, "7%")
            @test_throws ArgumentError min_support_count(5, minsup)
            for (_, mine) in MINERS
                @test_throws ArgumentError mine(PAPER_DB, minsup)
            end
        end
        @test_throws ArgumentError min_support_count(-1, 0.5)
        for value in ("", "%", "7%%", "abc", "0", "-7%", "101%", "NaN", "Inf", "1e-9999")
            @test_throws ArgumentError parse_minsup(value)
        end
    end

    @testset "SPMF format I/O" begin
        mktempdir() do dir
            input = joinpath(dir, "in.txt")
            write(input, "# comment\n5 2 7 4\n3 5 2 1\n\n3 2 1 9\n@meta\n1 4 8\n1 4 3 2 6\n")
            @test read_spmf(input) == PAPER_DB

            out = joinpath(dir, "out.txt")
            res = negfin_basic(read_spmf(input), 0.4)
            write_spmf(out, res)
            @test read_spmf_output(out) == to_dict(res)
            @test occursin(r"^1 2 3 #SUP: 3$"m, read(out, String))
        end
        @test parse_minsup("40%") ≈ 0.4
        @test parse_minsup("0.4") ≈ 0.4
        @test min_support_count(5, 0.4) == 2
        @test min_support_count(10, 0.25) == 3      # rounds up like SPMF
    end

    @testset "Command-line arguments (main.jl)" begin
        mktempdir() do dir
            input = joinpath(dir, "in.txt")
            write(input, join([join(t, ' ') for t in PAPER_DB], '\n'))
            julia = Base.julia_cmd()
            main = joinpath(ROOT, "main.jl")
            for (k, minsup) in enumerate(("40%", "0.4"))
                out = joinpath(dir, "out$k.txt")
                @test success(pipeline(`$julia $main $input $out $minsup`; stdout = devnull))
                @test length(read_spmf_output(out)) == 12
            end
            for flag in ("--optimized", "--compact")
                out = joinpath(dir, lstrip(flag, '-') * ".txt")
                write(out, "old result")
                @test success(pipeline(`$julia $main $flag $input $out 40%`; stdout = devnull))
                @test read(out) == read(joinpath(dir, "out1.txt"))
            end
            @test !success(pipeline(`$julia $main $input`; stderr = devnull))      # missing arguments

            for bad_flag in ("--optimize", "-o")
                unknown_flag = ignorestatus(`$julia $main $bad_flag $input 40%`)
                flag_error = IOBuffer()
                process = run(pipeline(unknown_flag; stdout = devnull, stderr = flag_error))
                @test process.exitcode == 1
                @test occursin("Invalid flag: $bad_flag", String(take!(flag_error)))
            end

            invalid = joinpath(dir, "invalid.txt")
            error_log = joinpath(dir, "error.txt")
            command = ignorestatus(`$julia $main $input $invalid 101%`)
            process = run(pipeline(command; stdout = devnull, stderr = error_log))
            @test process.exitcode == 1
            @test occursin("minsup must be a ratio", read(error_log, String))
            @test !isfile(invalid)
        end
    end

    @testset "Comparison with SPMF" begin
        rows = String[]
        for (name, minsup) in CONFIGS
            ref_path = reference_path(name, minsup)
            if !isfile(ref_path)
                @test_skip "missing $ref_path (run tests/make_spmf_reference.jl)"
                continue
            end
            ref = read_spmf_output(ref_path)
            db = read_spmf(dataset_path(name))
            @testset "$name @ $minsup ($label)" for (label, mine) in MINERS
                result = mine(db, minsup)
                ours = to_dict(result)
                matched = count(((k, v),) -> get(ref, k, -1) == v, ours)
                precision = isempty(result) ? 1.0 : matched / length(result)
                recall = isempty(ref) ? 1.0 : matched / length(ref)
                @test length(result) == length(ref)
                @test ours == ref
                push!(rows, @sprintf("| %s | %g | %s | %d | %d | %d | %.2f%% | %.2f%% |", name, minsup,
                                     label, length(ref), length(result), matched, 100precision, 100recall))
            end
        end
        if !isempty(rows)
            mkpath(joinpath(ROOT, "results"))
            report = """
            # negFIN (Julia) vs SPMF

            Matched = itemsets present in both with the same support.
            Precision = matched / our itemset count; Recall = matched / SPMF itemset count.

            | Dataset | minsup | Version | SPMF | negFIN (Julia) | Matched | Precision | Recall |
            |---|---|---|---|---|---|---|---|
            $(join(rows, '\n'))
            """
            write(joinpath(ROOT, "results", "spmf_comparison.md"), report)
            println(report)
        end
    end
end

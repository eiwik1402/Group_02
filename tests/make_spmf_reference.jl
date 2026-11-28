# Generate reference results with SPMF (SPMF's NegFIN algorithm) for every configuration
# in tests/configs.jl. Requires Java 25+ (a recent spmf.jar).
#
#   julia tests/make_spmf_reference.jl
#   JAVA="C:/path/to/java.exe" julia tests/make_spmf_reference.jl   # choose the java binary
#
# Configurations that already have a reference file are skipped (delete the file to regenerate).

include(joinpath(@__DIR__, "configs.jl"))

const JAVA = get(ENV, "JAVA", "java")
const JAR = joinpath(ROOT, "spmf", "spmf.jar")

mkpath(dirname(reference_path("x", 0)))
for (name, minsup) in CONFIGS
    out = reference_path(name, minsup)
    if isfile(out)
        println("skip  $name @ $minsup (exists)")
        continue
    end
    println("SPMF    $name @ $minsup ...")
    # Java on Windows cannot handle paths with Unicode characters
    # → run from the repo root and pass RELATIVE paths (ASCII characters only).
    rel(p) = relpath(p, ROOT)
    cmd = `$JAVA -Xmx4g -jar $(rel(JAR)) run NegFIN $(rel(dataset_path(name))) $(rel(out)) $minsup`
    t = @elapsed run(Cmd(cmd; dir = ROOT))
    println("        xong sau $(round(t; digits = 2)) s, $(countlines(out)) itemset")
end

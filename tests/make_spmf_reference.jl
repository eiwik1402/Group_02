# Sinh kết quả tham chiếu bằng SPMF (thuật toán NegFIN của SPMF) cho mọi cấu hình
# trong tests/configs.jl. Cần Java 25+ (spmf.jar bản mới).
#
#   julia tests/make_spmf_reference.jl
#   JAVA="C:/path/to/java.exe" julia tests/make_spmf_reference.jl   # chỉ định java
#
# Cấu hình nào đã có file tham chiếu sẽ được bỏ qua (xoá file để sinh lại).

include(joinpath(@__DIR__, "configs.jl"))

const JAVA = get(ENV, "JAVA", "java")
const JAR = joinpath(ROOT, "spmf", "spmf.jar")

mkpath(dirname(reference_path("x", 0)))
for (name, minsup) in CONFIGS
    out = reference_path(name, minsup)
    if isfile(out)
        println("bỏ qua  $name @ $minsup (đã có)")
        continue
    end
    println("SPMF    $name @ $minsup ...")
    # Java trên Windows không xử lý được đường dẫn có ký tự Unicode (vd "Đồ án")
    # → chạy từ thư mục gốc và truyền đường dẫn TƯƠNG ĐỐI (chỉ gồm ký tự ASCII).
    rel(p) = relpath(p, ROOT)
    cmd = `$JAVA -Xmx4g -jar $(rel(JAR)) run NegFIN $(rel(dataset_path(name))) $(rel(out)) $minsup`
    t = @elapsed run(Cmd(cmd; dir = ROOT))
    println("        xong sau $(round(t; digits = 2)) s, $(countlines(out)) itemset")
end

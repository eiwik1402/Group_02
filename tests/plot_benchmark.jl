# Vẽ biểu đồ thời gian, bộ nhớ và scalability từ results/stats/benchmark.csv
# (sinh bởi tests/test_benchmark.jl). Hình lưu vào results/figures/.
#
#   julia tests/plot_benchmark.jl
#
# Cần gói Plots (không nằm trong Project.toml vì thuật toán chỉ dùng thư viện chuẩn):
#   julia -e 'import Pkg; Pkg.add("Plots")'
#
# Hình sinh ra:
#   time_vs_minsup.png      thời gian theo minsup, mỗi CSDL một ô
#   memory_vs_minsup.png    bộ nhớ đỉnh theo minsup, mỗi CSDL một ô
#   scalability_time.png    thời gian theo số giao dịch
#   scalability_memory.png  bộ nhớ đỉnh theo số giao dịch

ENV["GKSwstype"] = "100"   # cho phép vẽ khi không có màn hình (Colab, máy chủ)
using Plots
include(joinpath(@__DIR__, "configs.jl"))

# ---- Các tuỳ chỉnh -----------------------------------------------------------
# Nhãn để dạng không dấu vì font mặc định của GR có thể thiếu ký tự tiếng Việt.
const VARIANTS = [("basic", "negFIN", :circle)]
const TIME_LABEL = "Time (s)"
const MEMORY_LABEL = "Peak memory (MB)"
const MINSUP_LABEL = "minsup (%)"
const SIZE_LABEL = "Transactions"
const MEMORY_COLUMN = :peak_rss_mb   # đổi thành :alloc_mb nếu muốn vẽ tổng cấp phát
const TIME_LOG_SCALE = false         # true: trục thời gian theo log10
const PANEL_SIZE = (420, 320)        # kích thước mỗi ô (px)
# ------------------------------------------------------------------------------

"""Đọc CSV thành vector NamedTuple, mọi trường là chuỗi."""
function read_rows(path)
    lines = filter(!isempty, readlines(path))
    names = Tuple(Symbol.(split(lines[1], ',')))
    return [NamedTuple{names}(Tuple(String.(split(l, ',')))) for l in lines[2:end]]
end

num(row, col) = parse(Float64, getfield(row, col))

"""Một ô: mỗi phiên bản một đường của cột `ycol` theo `xof(row)`."""
function panel(rows, xof, ycol; title, xlabel, ylabel, xflip = false, logy = false)
    p = plot(; title, xlabel, ylabel, xflip, legend = :best,
             yscale = logy ? :log10 : :identity, titlefontsize = 11, guidefontsize = 9)
    for (variant, label, marker) in VARIANTS
        rs = sort(filter(r -> r.variant == variant, rows); by = xof)
        isempty(rs) && continue
        plot!(p, xof.(rs), [num(r, ycol) for r in rs]; label, marker, linewidth = 2)
    end
    return p
end

"""Ghép các ô (mỗi CSDL một ô) thành một hình rồi lưu."""
function save_grid(rows, filename, xof, ycol; kwargs...)
    datasets = unique(r.dataset for r in rows)
    isempty(datasets) && return
    panels = [panel(filter(r -> r.dataset == d, rows), xof, ycol; title = d, kwargs...) for d in datasets]
    ncols = min(length(panels), 4)
    nrows = cld(length(panels), ncols)
    fig = plot(panels...; layout = length(panels),
               size = (PANEL_SIZE[1] * ncols, PANEL_SIZE[2] * nrows), margin = 5Plots.mm)
    path = joinpath(FIGURES_DIR, filename)
    savefig(fig, path)
    println("Đã ghi ", relpath(path, ROOT))
end

isfile(STATS_CSV) || error("chưa có $STATS_CSV, hãy chạy tests/test_benchmark.jl trước")
rows = read_rows(STATS_CSV)
by_minsup = filter(r -> r.experiment == "minsup", rows)
by_size = filter(r -> r.experiment == "scalability", rows)
mkpath(FIGURES_DIR)

minsup_pct(r) = 100 * num(r, :minsup)
transactions(r) = num(r, :transactions)

# Trục minsup đảo chiều: minsup giảm dần từ trái sang phải, bài toán khó dần.
save_grid(by_minsup, "time_vs_minsup.png", minsup_pct, :time_s;
          xlabel = MINSUP_LABEL, ylabel = TIME_LABEL, xflip = true, logy = TIME_LOG_SCALE)
save_grid(by_minsup, "memory_vs_minsup.png", minsup_pct, MEMORY_COLUMN;
          xlabel = MINSUP_LABEL, ylabel = MEMORY_LABEL, xflip = true)
save_grid(by_size, "scalability_time.png", transactions, :time_s;
          xlabel = SIZE_LABEL, ylabel = TIME_LABEL)
save_grid(by_size, "scalability_memory.png", transactions, MEMORY_COLUMN;
          xlabel = SIZE_LABEL, ylabel = MEMORY_LABEL)

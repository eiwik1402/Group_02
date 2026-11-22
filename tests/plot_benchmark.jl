# Đường dẫn tương thích cho lệnh vẽ cũ. Python cần Matplotlib.
python = get(ENV, "PYTHON", "python3")
script = joinpath(@__DIR__, "plot_benchmark.py")
run(`$python $script $ARGS`)

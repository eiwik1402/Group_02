# Compatibility entry point for the old plotting command. Python needs Matplotlib.
python = get(ENV, "PYTHON", "python3")
script = joinpath(@__DIR__, "plot_benchmark.py")
run(`$python $script $ARGS`)

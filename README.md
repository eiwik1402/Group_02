# negFIN_FIM
Team Project 1 - Data Mining and Applications - CSC14003

**Group ID:** 2

| Full name | Student ID |
| --- | --- |
| Nguyễn Minh Khoa | 24127188 |
| Hoàng Trung Kiên | 24127194 |

## Running the Julia versions

Julia 1.9 or later is required. All versions use only the standard library. Run the commands from the repo root.

```sh
julia --project=. main.jl data/toy/paper_example.txt basic.txt 40%
julia --project=. main.jl --optimized data/toy/paper_example.txt optimized.txt 40%
julia --project=. main.jl --compact data/toy/paper_example.txt compact.txt 40%
```

The `--compact` version stores BMC-tree nodes by index in a shared bitmap pool and writes each frequent itemset as soon as it is generated. The `negfin_compact(db, minsup)` API returns a vector of results. The callback API `negfin_compact(emit, db, minsup)` handles each itemset in place and returns the number of itemsets emitted.

## Testing and benchmarking

```sh
julia --project=. tests/test_correctness.jl
julia --project=. tests/test_benchmark.jl --compare
```

Output excerpt from the last run on Julia 1.11.4. All three versions match SPMF on seven datasets. [Full comparison table](results/stats/spmf_comparison.md)

```text
Test Summary: | Pass  Total   Time
negFIN        |  966    966  33.1s
```

## Chapter 2 · Experiments and evaluation

Use Julia 1.11 or later, Python 3 and JDK 25 or later on `PATH`. Install Matplotlib with `python3 -m pip install matplotlib` to draw the charts. The Chapter 2 input datasets are in `data/benchmark/`. [SPMF datasets](https://www.philippe-fournier-viger.com/spmf/datasets.php)

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

- Chess, Mushroom, Retail and T10I4D100K are used for the SPMF comparison, the `minsup` charts and the peak RAM comparison. Time per `minsup` is the mean of 10 valid runs after warm-up, measured from reading the data until the results are written.
- Accidents is used for scalability, at 10%, 25%, 50%, 75% and 100% of the transactions.
- Synthetic data is used to measure the effect of transaction length from 5 to 25 items, with seed 42.
- Add `--smoke` to the benchmark command for a trial run. The Julia–SPMF comparison then uses one warm-up pair and one measured pair that may include JIT. Results are saved in `results/smoke/`. Pass dataset names to run a subset, saved in `results/partial/`. You can choose another folder with the `NEGFIN_BENCHMARK_DIR` variable and pass that folder path to the plotting script.

Full results are in `results/stats/`. [Summary CSV](results/stats/benchmark.csv) · [Per-run measurements](results/stats/benchmark_runs.csv) · [Measurement environment](results/stats/benchmark_environment.txt)

Detailed numbers and the measurement procedure are in Chapter II of the [report](docs/Report.pdf). The [demo notebook](notebooks/demo.ipynb) uses a Python kernel on Colab and calls the Julia scripts from the command line. [Open the demo on Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/demo.ipynb)

## Chapter 3 · Application 1 · Market basket analysis

The report and Python code for Application 1 are in two notebooks, one per runtime environment. Both prepare the UCI Online Retail data, call negFIN Compact from the shared Julia code, rank the top 10 rules by lift and interpret their business meaning. [UCI Online Retail source](https://archive.ics.uci.edu/dataset/352/online%2Bretail)

- **Local.** Install Julia 1.9 or later on `PATH` and open the notebook from the project checkout with a Python 3 kernel. [Local notebook](notebooks/application_1_local.ipynb)
- **Google Colab.** Use a Python 3 runtime and choose **Run all**. The notebook clones the Julia code from the `main` branch of the public repo without a token and installs Julia if needed. [Colab notebook](notebooks/application_1_colab.ipynb) · [Open on Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/application_1_colab.ipynb)

The CLI script can also be run on its own from the repo root.

```sh
python3 -m pip install openpyxl==3.1.5
python3 scripts/market_basket.py --comparison-minsup 0.02 --comparison-minsup 0.005
python3 -m unittest discover -s tests -p test_market_basket.py
```

The script needs Python 3.9 or later and Julia 1.9 or later. By default it only runs at `--minsup`. Add `--comparison-minsup` once per extra threshold to run the comparison thresholds used in the notebook. By default, downloaded data and intermediate files go to `results/market_basket_run/`. If you have already downloaded the ZIP or XLSX from UCI, pass `--input` to the script, or set `NEGFIN_ONLINE_RETAIL` to the file path before running the notebook.

Reference results are available as CSV and JSON. [Top 10 table](results/market_basket/top10_rules.csv) · [Run statistics](results/market_basket/summary.json)

### Application 2 · Visual pattern mining on image data

The report and Python code for Application 2 are in two notebooks, one per runtime environment. Both take a balanced sample of 960 images from 12 Caltech-101 classes (80 images per class) and turn each image into a transaction with Bag of Visual Words. Each image keeps the 30 visual words with the highest tf-idf, taken from a 500-word codebook built with SIFT and k-means. The notebook then calls negFIN Optimized from the shared Julia code to mine frequent itemsets on all images and on each class. Characteristic patterns are re-measured with 2-fold validation on images not used for mining. Finally, the notebook maps patterns back to keypoint positions to detect an image-border bias and verifies it by cropping the border and mining again. [Data on Kaggle](https://www.kaggle.com/datasets/hoangkien1402/dataset-ud2-nhom2-khai-thac-du-lieu)

- **Local.** Install Julia 1.9 or later on `PATH` and install `opencv-python-headless`, `scikit-learn`, `numpy`, `pandas` and `matplotlib`. Extract the `raw/` folder from Kaggle into `data/dataset_application_2/raw/`, then open the notebook from the project checkout with a Python 3 kernel. Preprocessing results are written to `data/dataset_application_2/processed/`. [Local notebook](notebooks/application_2_local.ipynb)
- **Google Colab.** Use a Python 3 runtime and choose **Run all**. The notebook clones the Julia code from the `main` branch, installs Julia if needed, then downloads the data ZIP from Kaggle and extracts it. If the automatic download fails, the notebook lets you upload the ZIP manually. If you already have the ZIP or the `raw/` folder, set `NEGFIN_UD2_INPUT` to its path. [Colab notebook](notebooks/application_2_colab.ipynb) · [Open on Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/application_2_colab.ipynb)

## Quick links

- **Demo:** [Open in Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/demo.ipynb)
- **Application 1 · Market basket analysis:** [Open in Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/application_1_colab.ipynb)
- **Application 2 · Visual pattern mining:** [Open in Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/application_2_colab.ipynb)
- **Report:** [docs/Report.pdf](docs/Report.pdf)
- **Original negFIN paper:** [docs/references/NEGFINarticle_reference.pdf](docs/references/NEGFINarticle_reference.pdf)

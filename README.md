# negFIN_FIM
Team Project 1 - Data Mining and Applications - CSC14003

**Group ID:** 2

| Họ tên | MSSV |
| --- | --- |
| Nguyễn Minh Khoa | 24127188 |
| Hoàng Trung Kiên | 24127194 |

## Chạy các phiên bản Julia

Cần Julia 1.9 trở lên. Các phiên bản dùng thư viện chuẩn. Chạy lệnh từ thư mục gốc của repo.

```sh
julia --project=. main.jl data/toy/paper_example.txt basic.txt 40%
julia --project=. main.jl --optimized data/toy/paper_example.txt optimized.txt 40%
julia --project=. main.jl --compact data/toy/paper_example.txt compact.txt 40%
```

Bản `--compact` lưu nút BMC-tree theo chỉ số trong một vùng bitmap chung và ghi từng tập phổ biến khi được sinh. API `negfin_compact(db, minsup)` trả về một vector kết quả. API callback `negfin_compact(emit, db, minsup)` xử lý từng tập tại chỗ và trả số tập đã phát.

## Kiểm thử và đo hiệu năng

```sh
julia --project=. tests/test_correctness.jl
julia --project=. tests/test_benchmark.jl --compare
```

Trích output lần chạy cuối trên Julia 1.11.4. Cả ba phiên bản khớp SPMF trên bảy bộ dữ liệu. [Bảng đối chiếu đầy đủ](results/spmf_comparison.md)

```text
Test Summary: | Pass  Total   Time
negFIN        |  966    966  33.1s
```

## Chương 2 · Thực nghiệm và đánh giá

Dùng Julia 1.11 trở lên, Python 3 và JDK 25 trở lên trên `PATH`. Cài Matplotlib bằng `python3 -m pip install matplotlib` để vẽ biểu đồ. Các bộ dữ liệu đầu vào của Chương 2 nằm trong `data/benchmark/`. [Nguồn dữ liệu SPMF](https://www.philippe-fournier-viger.com/spmf/datasets.php)

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

- Chess, Mushroom, Retail và T10I4D100K dùng cho so khớp SPMF, đồ thị theo `minsup` và so sánh RAM đỉnh. Thời gian theo `minsup` lấy trung bình của 10 lượt hợp lệ sau warm-up, từ lúc đọc dữ liệu đến khi ghi xong kết quả.
- Accidents dùng cho scalability, tại 10%, 25%, 50%, 75% và 100% số giao dịch.
- Dữ liệu tổng hợp dùng để đo ảnh hưởng của chiều dài giao dịch từ 5 đến 25 item, với seed 42.
- Thêm `--smoke` vào lệnh benchmark để chạy thử. Phần so sánh Julia–SPMF dùng một cặp warm-up và một cặp đo có thể gồm JIT. Kết quả lưu trong `results/smoke/`. Chỉ định tên CSDL để chạy một phần và lưu trong `results/partial/`. Có thể chọn thư mục khác bằng biến `NEGFIN_BENCHMARK_DIR` và chỉ định đường dẫn thư mục đó cho script vẽ.

Kết quả đầy đủ nằm trong `results/stats/`. [CSV tổng hợp](results/stats/benchmark.csv) · [Số đo từng lượt](results/stats/benchmark_runs.csv) · [Môi trường đo](results/stats/benchmark_environment.txt)

Số liệu chi tiết và quy trình đo nằm trong [phân tích Chương 2](results/chapter2_evaluation.md). [Notebook demo](notebooks/demo.ipynb) dùng kernel Python trên Colab và gọi các script Julia qua dòng lệnh. [Mở demo trên Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/demo.ipynb)

## Chương 3 · Ứng dụng 1 · Phân tích giỏ hàng

Báo cáo và mã Python của Ứng dụng 1 nằm trong hai notebook tương ứng với môi trường chạy. Cả hai chuẩn bị dữ liệu UCI Online Retail, gọi negFIN Compact từ mã Julia dùng chung, rồi xếp top 10 luật theo lift và diễn giải ý nghĩa kinh doanh. [Nguồn UCI Online Retail](https://archive.ics.uci.edu/dataset/352/online%2Bretail)

- **Local.** Cài Julia 1.9 trở lên trên `PATH` và mở notebook từ checkout của dự án với kernel Python 3. [Notebook local](notebooks/ung_dung_1_local.ipynb)
- **Google Colab.** Dùng runtime Python 3 và chọn **Run all**. Notebook clone mã Julia từ nhánh `main` của repo công khai mà không cần token và cài Julia nếu cần. [Notebook Colab](notebooks/ung_dung_1_colab.ipynb) · [Mở trên Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/ung_dung_1_colab.ipynb)

Có thể chạy script CLI riêng từ thư mục gốc của repo.

```sh
python3 -m pip install openpyxl==3.1.5
python3 scripts/market_basket.py --comparison-minsup 0.02 --comparison-minsup 0.005
python3 -m unittest discover -s tests -p test_market_basket.py
```

Script dùng Python 3.9 trở lên và Julia 1.9 trở lên. Mặc định chỉ chạy ở `--minsup`. Thêm từng `--comparison-minsup` để chạy các ngưỡng đối chiếu như trong notebook. Mặc định dữ liệu tải về và tệp trung gian nằm trong `results/market_basket_run/`. Nếu đã tải ZIP hoặc XLSX từ UCI, truyền `--input` cho script hoặc đặt `NEGFIN_ONLINE_RETAIL` thành đường dẫn tới tệp trước khi chạy notebook.

Kết quả tham chiếu có sẵn dưới dạng CSV và JSON. [Bảng top 10](results/market_basket/top10_rules.csv) · [Thống kê lần chạy](results/market_basket/summary.json)

[Bài báo gốc của negFIN](docs/references/NEGFINarticle_reference.pdf)

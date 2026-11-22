# negFIN_FIM
Team Project 1 - Data Mining and Applications - CSC14003

## Chạy hai phiên bản Julia

Cần Julia 1.9 trở lên. Hai phiên bản dùng thư viện chuẩn. Chạy lệnh từ thư mục gốc của repo.

```sh
julia --project=. main.jl data/toy/paper_example.txt basic.txt 40%
julia --project=. main.jl --optimized data/toy/paper_example.txt optimized.txt 40%
```

## Kiểm thử và đo hiệu năng

```sh
julia --project=. tests/test_correctness.jl
julia --project=. tests/test_benchmark.jl --compare
```

Lần kiểm tra gần nhất đạt 520/520 kiểm tra.

## Chương 2 · Thực nghiệm và đánh giá

Dùng Julia và Java 25 trở lên để chạy SPMF. Dùng Python với Matplotlib để vẽ biểu đồ. Cài Matplotlib trong môi trường Python bằng `python3 -m pip install matplotlib`. Các bộ dữ liệu đầu vào của Chương 2 nằm trong `data/benchmark/`.

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

- Chess, Mushroom, Retail và T10I4D100K dùng cho so khớp SPMF, đồ thị theo `minsup` và so sánh RAM đỉnh.
- Accidents dùng cho scalability, tại 10%, 25%, 50%, 75% và 100% số giao dịch.
- Dữ liệu tổng hợp dùng để đo ảnh hưởng của chiều dài giao dịch từ 5 đến 25 item, với seed 42.
- Thêm `--smoke` vào lệnh benchmark để chạy nhanh. Kết quả này nằm trong `results/smoke/`. Chỉ định tên CSDL để chạy một phần và lưu trong `results/partial/`. Có thể chọn thư mục khác bằng biến `NEGFIN_BENCHMARK_DIR` và chỉ định đường dẫn thư mục đó cho script vẽ.

Số liệu chi tiết và quy trình đo nằm trong [phân tích Chương 2](results/benchmark_sweep.md). [Notebook demo](notebooks/demo.ipynb) dùng kernel Python trên Colab và gọi các script Julia qua dòng lệnh.

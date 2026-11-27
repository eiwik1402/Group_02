# negFIN_FIM
Team Project 1 - Data Mining and Applications - CSC14003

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

Lần kiểm tra gần nhất đạt 762/762 kiểm tra.

## Chương 2 · Thực nghiệm và đánh giá

Dùng Julia 1.11 trở lên, Python 3 và JDK 25 trở lên trên `PATH`. Cài Matplotlib bằng `python3 -m pip install matplotlib` để vẽ biểu đồ. Các bộ dữ liệu đầu vào của Chương 2 nằm trong `data/benchmark/`.

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

- Chess, Mushroom, Retail và T10I4D100K dùng cho so khớp SPMF, đồ thị theo `minsup` và so sánh RAM đỉnh. Thời gian theo `minsup` lấy trung bình của 10 lượt hợp lệ sau warm-up, từ lúc đọc dữ liệu đến khi ghi xong kết quả.
- Accidents dùng cho scalability, tại 10%, 25%, 50%, 75% và 100% số giao dịch.
- Dữ liệu tổng hợp dùng để đo ảnh hưởng của chiều dài giao dịch từ 5 đến 25 item, với seed 42.
- Thêm `--smoke` vào lệnh benchmark để chạy nhanh. Kết quả này nằm trong `results/smoke/`. Chỉ định tên CSDL để chạy một phần và lưu trong `results/partial/`. Có thể chọn thư mục khác bằng biến `NEGFIN_BENCHMARK_DIR` và chỉ định đường dẫn thư mục đó cho script vẽ.

Kết quả đầy đủ nằm trong `results/stats/`. [CSV tổng hợp](results/stats/benchmark.csv) · [Số đo từng lượt](results/stats/benchmark_runs.csv) · [Môi trường đo](results/stats/benchmark_environment.txt)

Số liệu chi tiết và quy trình đo nằm trong [phân tích Chương 2](results/chapter2_evaluation.md). [Notebook demo](notebooks/demo.ipynb) dùng kernel Python trên Colab và gọi các script Julia qua dòng lệnh.

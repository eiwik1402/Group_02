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

Dùng Julia và Java 25 trở lên để chạy SPMF. Dùng Python với Matplotlib để vẽ biểu đồ. Cài Matplotlib trong môi trường Python bằng `python3 -m pip install matplotlib`. Các bộ dữ liệu đầu vào của Chương 2 nằm trong `data/benchmark/`.

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

- Chess, Mushroom, Retail và T10I4D100K dùng cho so khớp SPMF, đồ thị theo `minsup` và so sánh RAM đỉnh.
- Accidents dùng cho scalability, tại 10%, 25%, 50%, 75% và 100% số giao dịch.
- Dữ liệu tổng hợp dùng để đo ảnh hưởng của chiều dài giao dịch từ 5 đến 25 item, với seed 42.
- Thêm `--smoke` vào lệnh benchmark để chạy nhanh. Kết quả này nằm trong `results/smoke/`. Chỉ định tên CSDL để chạy một phần và lưu trong `results/partial/`. Có thể chọn thư mục khác bằng biến `NEGFIN_BENCHMARK_DIR` và chỉ định đường dẫn thư mục đó cho script vẽ.

Số liệu chi tiết và quy trình đo nằm trong [phân tích Chương 2](results/chapter2_evaluation.md). [Notebook demo](notebooks/demo.ipynb) dùng kernel Python trên Colab và gọi các script Julia qua dòng lệnh.

## Chương 3 · Ứng dụng 1 · Phân tích giỏ hàng

Báo cáo và mã thực nghiệm của Ứng dụng 1 nằm trong cùng notebook. Nội dung đi từ chuẩn bị dữ liệu UCI Online Retail đến khai thác bằng negFIN Compact, xếp top 10 luật theo lift và diễn giải ý nghĩa kinh doanh. Trên Colab, chọn **Run all** với kernel Python 3. [Notebook Chương 3](notebooks/ung_dung_1.ipynb) · [Mở trên Google Colab](https://colab.research.google.com/github/eiwik1402/negFIN_FIM/blob/main/notebooks/ung_dung_1.ipynb)

Với repo riêng tư, thêm `NEGFIN_GITHUB_TOKEN` trong **Colab → Secrets** và bật **Notebook access**. Dùng token có quyền đọc repo. Nếu GitHub cho phép chọn repo này khi tạo fine-grained token, chọn riêng `negFIN_FIM` với quyền **Contents: Read-only**. Nếu link Colab chưa mở được bản notebook, mở file `.ipynb` qua **File → Upload notebook**. [Hướng dẫn tạo token và giới hạn quyền của GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)

Có thể chạy cùng quy trình từ thư mục gốc của repo.

```sh
python3 -m pip install openpyxl==3.1.5
python3 scripts/market_basket.py
python3 -m unittest discover -s tests -p test_market_basket.py
```

Script dùng Python 3.9 trở lên và Julia 1.9 trở lên. Mặc định dữ liệu tải về và tệp trung gian nằm trong `results/market_basket_run/`. Nếu đã tải ZIP hoặc XLSX từ UCI, truyền `--input` cho script hoặc đặt `NEGFIN_ONLINE_RETAIL` thành đường dẫn tới tệp trước khi chạy notebook.

Kết quả tham chiếu có sẵn dưới dạng CSV và JSON. [Bảng top 10](results/market_basket/top10_rules.csv) · [Thống kê lần chạy](results/market_basket/summary.json)

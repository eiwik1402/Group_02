# negFIN_FIM
Team Project 1 - Data Mining and Applications - CSC14003

## Chạy hai phiên bản Julia

Cần Julia 1.9 trở lên. Hai phiên bản dùng thư viện chuẩn. Chạy lệnh từ thư mục gốc của repo.

```sh
julia --project=. main.jl data/toy/paper_example.txt basic.txt 40%
julia --project=. main.jl --optimized data/toy/paper_example.txt optimized.txt 40%
```

`negfin_optimized` tái sử dụng vùng nhớ để xử lý các giao dịch khi dựng BMC-tree.
Khi xét một ứng viên, hàm lọc NegNodeset và cộng số giao dịch bị mất trong cùng một lượt duyệt.
Ứng viên bị loại sớm khi tổng đã vượt `support_cha - minsup_count`.

## Kiểm thử và đo hiệu năng

```sh
julia --project=. tests/test_correctness.jl
julia --project=. tests/test_benchmark.jl --compare
```

Bộ test so từng itemset và support của cả hai bản với tệp tham chiếu SPMF trên 7 bộ dữ liệu.
Lần chạy trên Julia 1.11.4 đạt **468/468** kiểm tra.
Benchmark chạy ba cấu hình trên mỗi bộ dữ liệu để đo riêng tác động của tỉa sớm và phần tái sử dụng vùng nhớ khi dựng cây.
Xem [bảng so khớp](results/spmf_comparison.md) và [bảng benchmark](results/benchmark.md).

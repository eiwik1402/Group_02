# Benchmark negFIN cơ bản và tối ưu

Julia 1.11.4, apple-m1, 1 luồng Julia. Mỗi phiên bản chạy trong một tiến trình riêng.
Thời gian là trung vị của 5 lần chạy sau khi làm nóng, bỏ thời gian đọc và ghi file.
Các cột cấp phát là tổng dung lượng cấp phát trong lần chạy có thời gian trung vị, tính bằng MiB.
Phiên bản chỉ tỉa dùng vòng duyệt NegNodeset tối ưu. Phiên bản tối ưu còn tái sử dụng vùng nhớ khi dựng BMC-tree.
Chạy lại bằng `julia --project=. tests/test_benchmark.jl --compare`. Số liệu theo cấu hình nằm ở `results/stats/optimization.csv`.

| CSDL | minsup | Itemset | Cơ bản (ms) | Chỉ tỉa (ms) | Tối ưu (ms) | Tăng tốc | Cơ bản (MiB) | Chỉ tỉa (MiB) | Tối ưu (MiB) | Giảm cấp phát |
|---|---|---|---|---|---|---|---|---|---|---|
| chess | 0.7 | 48731 | 18.39 | 20.08 | 14.08 | 1.31x | 45.71 | 41.93 | 37.29 | 18.4% |
| mushrooms | 0.2 | 53337 | 23.68 | 23.61 | 21.85 | 1.08x | 54.11 | 49.21 | 37.01 | 31.6% |
| connect | 0.9 | 27127 | 142.99 | 139.84 | 114.20 | 1.25x | 455.51 | 455.08 | 357.15 | 21.6% |
| pumsb | 0.85 | 20527 | 164.99 | 162.09 | 148.98 | 1.11x | 353.31 | 343.81 | 272.71 | 22.8% |
| retail | 0.005 | 580 | 306.77 | 127.56 | 100.50 | 3.05x | 521.24 | 171.76 | 132.18 | 74.6% |
| T10I4D100K | 0.005 | 1073 | 2223.88 | 895.16 | 842.36 | 2.64x | 6093.54 | 590.22 | 501.29 | 91.8% |
| accidents | 0.6 | 2074 | 742.97 | 738.50 | 542.83 | 1.37x | 1014.34 | 1003.23 | 511.39 | 49.6% |

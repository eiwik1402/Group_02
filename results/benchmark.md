# Benchmark negFIN: bản cơ bản và bản tối ưu

Julia 1.13.3, alderlake, 12 luồng. Thời gian là min của 3 lần chạy.
Bộ nhớ là tổng dung lượng cấp phát (MB) trong một lần chạy.

| CSDL | minsup | #itemset | Cơ bản (s) | Tối ưu (s) | Nhanh hơn | Cơ bản (MB) | Tối ưu (MB) | Giảm bộ nhớ |
|---|---|---|---|---|---|---|---|---|
| chess | 0.7 | 48731 | 0.019 | 0.015 | 1.3x | 46.8 | 12.9 | 3.6x |
| mushrooms | 0.2 | 53337 | 0.038 | 0.020 | 1.9x | 55.6 | 12.9 | 4.3x |
| connect | 0.9 | 27127 | 0.267 | 0.202 | 1.3x | 456.3 | 26.3 | 17.3x |
| pumsb | 0.85 | 20527 | 0.251 | 0.172 | 1.5x | 353.4 | 26.6 | 13.3x |
| retail | 0.005 | 580 | 0.553 | 0.096 | 5.8x | 533.2 | 49.3 | 10.8x |
| T10I4D100K | 0.005 | 1073 | 4.765 | 0.766 | 6.2x | 6426.6 | 904.9 | 7.1x |
| accidents | 0.6 | 2074 | 1.118 | 0.852 | 1.3x | 1200.5 | 116.0 | 10.4x |

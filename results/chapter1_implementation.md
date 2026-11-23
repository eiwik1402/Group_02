# Chương 1 — Cài đặt negFIN bằng Julia

## 1. Cài đặt cơ bản

Mã nguồn chia theo các bước của bài báo:

- **Bước 1 — BMC-tree (Algorithm 1).** Đếm support, giữ item phổ biến sắp theo support không giảm (`L1`). Mỗi nút giữ `count` và bitmap-code kiểu `BitVector`; bitmap của nút con bằng bitmap nút cha OR bit của item (Property 4). Sau đó duyệt cây gom N-info vào Nodeset của từng item. [construct_bmc_tree](../src/algorithm/negfin.jl#L33), [build_nodesets](../src/algorithm/negfin.jl#L68)
- **Bước 2–3 — cây tập phổ biến (Algorithm 4).** Ở mức 1, NegNodeset của tập 2 item lấy từ Nodeset theo Definition 10; ở mức sâu hơn, lấy từ NegNodeset của nút anh em theo Property 7. Support tính bằng `support(P) − Σcount(NegNodeset)` (Property 6, 8). Item làm mất 0 support được promote (Property 9) và sinh mọi tổ hợp cùng support. [construct_frequent_itemset_tree!](../src/algorithm/negfin.jl#L112)
- **Cấu trúc dữ liệu.** `NInfo`, `BMCNode`, `FITNode` trong [structures.jl](../src/structures.jl). Ba phiên bản `negfin_basic`, `negfin_optimized`, `negfin_compact` dùng chung luồng `mine_negfin` và khác nhau qua multiple dispatch trên kiểu buffer (`Nothing` hay `Vector`), nên bản cơ bản và bản tối ưu chạy đúng cùng một thuật toán.
- **Ngưỡng support.** `min_support_count` tìm số giao dịch nhỏ nhất thỏa `count / n ≥ minsup` bằng phép so sánh trên số hữu tỉ, tránh lỗi làm tròn Float64 ở các tập nằm đúng ngưỡng (ví dụ 7/100 với `minsup = 0.07`).

## 2. Tái tạo đúng kết quả

Chạy: `julia --project=. tests/test_correctness.jl`. Lần chạy lại ngày 23/11/2026 (Windows 11, Julia 1.13.3) cho kết quả **762/762 kiểm thử đạt**, 33,9 giây.

Các nhóm kiểm thử:

1. Ví dụ trong bài báo và CSDL toy `contextPasquier99` của SPMF, `minsup = 0.4`.
2. So với thuật toán vét cạn trên 200 CSDL ngẫu nhiên (seed 2026, 1–40 giao dịch, `minsup` từ 0,05 đến 1,0); cả ba phiên bản phải cho cùng kết quả.
3. Trường hợp biên: CSDL rỗng, item trùng trong giao dịch, mọi giao dịch giống nhau (2^10 − 1 tập, nhánh promotion), hơn 64 item (bitmap nhiều word), tập nằm đúng ngưỡng, tỉa quanh ngưỡng, promotion nhiều mức.
4. Kiểm tra `minsup` không hợp lệ, đọc/ghi SPMF và tham số dòng lệnh của `main.jl`.
5. So khớp từng cặp (itemset, support) với đầu ra SPMF tham chiếu lưu trong [tests/spmf_reference](../tests/spmf_reference).

**Bảng 1. Tỉ lệ đúng so với SPMF** (cả ba phiên bản cho cùng số liệu).

| CSDL | minsup | Số tập SPMF | Số tập negFIN | Khớp | Precision | Recall |
|---|---:|---:|---:|---:|---:|---:|
| chess | 70% | 48.731 | 48.731 | 48.731 | 100% | 100% |
| mushrooms | 20% | 53.337 | 53.337 | 53.337 | 100% | 100% |
| connect | 90% | 27.127 | 27.127 | 27.127 | 100% | 100% |
| pumsb | 85% | 20.527 | 20.527 | 20.527 | 100% | 100% |
| retail | 0,5% | 580 | 580 | 580 | 100% | 100% |
| T10I4D100K | 0,5% | 1.073 | 1.073 | 1.073 | 100% | 100% |
| accidents | 60% | 2.074 | 2.074 | 2.074 | 100% | 100% |

Precision = số tập khớp / số tập negFIN; Recall = số tập khớp / số tập SPMF. Một tập chỉ tính là khớp khi có cùng support. Bảy CSDL gồm cả dữ liệu dày (chess, connect, pumsb, mushrooms, accidents) và thưa (retail, T10I4D100K), vượt yêu cầu tối thiểu 5 CSDL. Chương 2 còn đối chiếu thêm 20 cấu hình `minsup` khác, đều khớp 100% ([benchmark_correctness.csv](stats/benchmark_correctness.csv)).

## 3. Tối ưu hóa bộ nhớ và tốc độ

### 3.1. Các kỹ thuật

| Kỹ thuật | Mô tả |
|---|---|
| Bitmap-code bằng `BitVector` | Mỗi nút BMC-tree giữ bitmap 1 bit/item; kiểm tra "item có trên đường đi" là một phép đọc bit. N-info tham chiếu bitmap của nút, không sao chép. |
| **Tỉa sớm (early pruning)** | Khi tính NegNodeset cho ứng viên, cộng dồn count và dừng ngay khi tổng vượt `support(P) − minsup_count`. Count luôn dương nên tổng không giảm, ứng viên chắc chắn bị loại. Bản cơ bản luôn duyệt hết và dựng đủ NegNodeset rồi mới so ngưỡng. |
| **Tái dùng buffer** | Dùng lại một vector chỉ số khi lọc/sắp xếp từng giao dịch lúc dựng BMC-tree, và một vector NInfo cho mọi ứng viên; chỉ sao chép khi ứng viên thật sự thành nút con. Bản cơ bản tạo mảng mới cho mỗi giao dịch (`unique` + `sort!`). |
| Bản Compact (bổ sung) | Nút BMC-tree lưu theo chỉ số trong mảng liên tục, bitmap là bitset `UInt64` dùng chung một vùng nhớ, NegNodeset chỉ giữ chỉ số `Int`; sinh tập cùng support theo nhu cầu thay vì dựng danh sách tổ hợp trung gian. |

### 3.2. Phương pháp đo

Chạy `julia --project=. tests/test_benchmark.jl --compare`. Máy đo: Apple M1, RAM 16 GiB, Julia 1.11.4, 1 luồng ([benchmark_environment.txt](stats/benchmark_environment.txt)). Mỗi phiên bản chạy trong tiến trình Julia riêng, làm nóng trước, rồi lấy **trung vị 5 lần chạy** của riêng hàm khai thác (không tính đọc/ghi file). Cột cấp phát là tổng bộ nhớ được cấp phát trong lần chạy trung vị. Để tách tác dụng từng kỹ thuật, có thêm phiên bản trung gian **"chỉ tỉa"**: bật tỉa sớm nhưng không tái dùng buffer khi dựng BMC-tree. Cả ba phiên bản cho cùng số tập phổ biến ở mọi cấu hình.

### 3.3. Kết quả

**Bảng 2. Thời gian khai thác và tổng cấp phát** ([optimization.csv](stats/optimization.csv)).

| CSDL | Loại | Số tập | Cơ bản (ms) | Chỉ tỉa (ms) | Tối ưu (ms) | Tăng tốc | Cơ bản (MiB) | Chỉ tỉa (MiB) | Tối ưu (MiB) | Giảm cấp phát |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| chess 70% | dày | 48.731 | 18,39 | 20,08 | 14,08 | 1,31× | 45,7 | 41,9 | 37,3 | 18,4% |
| mushrooms 20% | dày | 53.337 | 23,68 | 23,61 | 21,85 | 1,08× | 54,1 | 49,2 | 37,0 | 31,6% |
| connect 90% | dày | 27.127 | 142,99 | 139,84 | 114,20 | 1,25× | 455,5 | 455,1 | 357,2 | 21,6% |
| pumsb 85% | dày | 20.527 | 164,99 | 162,09 | 148,98 | 1,11× | 353,3 | 343,8 | 272,7 | 22,8% |
| accidents 60% | dày | 2.074 | 742,97 | 738,50 | 542,83 | 1,37× | 1.014,3 | 1.003,2 | 511,4 | 49,6% |
| retail 0,5% | thưa | 580 | 306,77 | 127,56 | 100,50 | **3,05×** | 521,2 | 171,8 | 132,2 | 74,6% |
| T10I4D100K 0,5% | thưa | 1.073 | 2.223,88 | 895,16 | 842,36 | **2,64×** | 6.093,5 | 590,2 | 501,3 | **91,8%** |

*Nhận xét:* Bản tối ưu thắng trên cả 7 CSDL với cùng đầu ra, nhưng mức lợi phụ thuộc mạnh vào loại dữ liệu: dữ liệu thưa tăng tốc 2,6–3,1×, dữ liệu dày chỉ 1,08–1,37×. Trên T10I4D100K, bản cơ bản cấp phát 6,09 GB cho chỉ 1.073 tập đầu ra, tức gần như toàn bộ chi phí nằm ở các ứng viên cuối cùng bị loại — đúng chỗ mà tỉa sớm nhắm tới.

![Thời gian và cấp phát của các phiên bản, so với bản cơ bản](figures/optimization_relative.png)

**Hình 1.** Thời gian khai thác (trái) và tổng cấp phát (phải) của từng phiên bản, tính theo phần trăm của bản cơ bản; số trên cột là bản tối ưu. Vẽ lại bằng `python tests/plot_optimization.py`. [Bản PDF](figures/optimization_relative.pdf)

*Nhận xét:* Hai kỹ thuật bổ sung cho nhau. Ở retail và T10I4D100K, cột "chỉ tỉa" đã tụt xuống khoảng 40% thời gian và 10–33% cấp phát; ở năm CSDL dày, cột này gần như ngang bản cơ bản và phần giảm chủ yếu đến từ bước tái dùng buffer.

**Bảng 3. Tách đóng góp của từng kỹ thuật** (tính từ Bảng 2; số âm là giảm).

| CSDL | Tỉa sớm: thời gian (chỉ tỉa so với cơ bản) | Tỉa sớm: cấp phát | Tái dùng buffer: thời gian (tối ưu so với chỉ tỉa) | Tái dùng buffer: cấp phát |
|---|---:|---:|---:|---:|
| chess | +9,2% | −8,3% | −29,9% | −11,1% |
| mushrooms | −0,3% | −9,1% | −7,5% | −24,8% |
| connect | −2,2% | −0,1% | −18,3% | −21,5% |
| pumsb | −1,8% | −2,7% | −8,1% | −20,7% |
| accidents | −0,6% | −1,1% | −26,5% | −49,0% |
| retail | **−58,4%** | **−67,0%** | −21,2% | −23,0% |
| T10I4D100K | **−59,7%** | **−90,3%** | −5,9% | −15,1% |

*Nhận xét:* **Tỉa sớm** quyết định trên dữ liệu thưa (−58–60% thời gian): BMC-tree lớn (106 nghìn và 646 nghìn nút) làm NegNodeset dài, trong khi hơn 98% ứng viên bị loại (theo Chương 2), nên dừng sớm bỏ được phần lớn vòng duyệt. Trên dữ liệu dày ở ngưỡng cao, ứng viên phần lớn là phổ biến nên hầu như không dừng sớm được; chess còn chậm hơn 9% (~1,7 ms) do chi phí `copy` NegNodeset cho nút con, nhưng mức này gần nhiễu đo. **Tái dùng buffer** có lợi tỉ lệ theo số giao dịch chứ không theo số tập đầu ra, nên mạnh nhất trên accidents (340.183 giao dịch: −27% thời gian, −49% cấp phát).

**Bảng 4. Thời gian GC và RAM đỉnh của tiến trình** (Đơn vị: MiB).

| CSDL | GC gốc | GC tối ưu (ms) | RSS đỉnh gốc | RSS đỉnh tối ưu |
|---|---:|---:|---:|---:|
| chess | 3,6 | 0,0 | 291,8 | 289,4 |
| mushrooms | 1,2 | 3,5 | 294,2 | 289,8 |
| connect | 10,5 | 7,5 | 359,5 | 349,7 |
| pumsb | 10,6 | 5,7 | 391,3 | 369,0 |
| accidents | 65,8 | 27,1 | 500,1 | 488,4 |
| retail | 133,2 | 14,5 | 457,8 | 356,8 |
| T10I4D100K | 745,6 | 210,5 | 1.368,6 | 765,8 |

*Nhận xét:* Giảm cấp phát kéo theo giảm GC và RAM, nhưng chỉ rõ trên dữ liệu thưa. Trên T10I4D100K, GC chiếm 33,5% thời gian bản cơ bản (745,6 ms) và RSS đỉnh giảm 44% (1.368,6 → 765,8 MiB); retail giảm 22%. Trên các bộ dày nhỏ RSS gần như không đổi, vì khoảng 280 MiB là của runtime Julia và cây BMC nhỏ. Bản Compact (đo ở Chương 2) đẩy xa thêm: trên T10I4D100K 0,5%, so với bản tối ưu nhanh hơn 2,6× và RSS đỉnh 766,6 → 475,1 MiB nhờ bitset `UInt64` liền mạch. [Chi tiết](chapter2_evaluation.md)

### 3.4. Giới hạn và điểm yếu

Số liệu đo trên một máy (Apple M1) với một ngưỡng `minsup` cho mỗi CSDL, và thời gian là trung vị của 5 lần chạy, nên các chênh lệch vài ms trên chess và mushrooms cần đọc thận trọng. Bảng 3 tách hai kỹ thuật theo thứ tự cố định (tỉa trước, buffer sau). Vì chưa có bản chỉ bật tái dùng buffer, phần tương tác giữa hai kỹ thuật chưa được định lượng. Trên dữ liệu dày, các tối ưu hầu như không giảm RAM, và tỉa sớm đứng một mình còn có thể chậm hơn bản cơ bản một chút.

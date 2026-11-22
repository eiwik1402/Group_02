# Chương 2 — Thực nghiệm và đánh giá negFIN

## Dữ liệu và phương pháp đo

Bốn bộ dữ liệu dùng để đối chiếu với SPMF và đo hiệu năng theo `minsup` là Chess, Mushroom, Retail và T10I4D100K. Accidents dùng riêng cho thí nghiệm khả năng mở rộng. Bảng 1 mô tả các file thực tế trong repo. Bản Mushroom của SPMF có 8.416 giao dịch, trong khi bảng của đề bài ghi 8.124. Cả hai chương trình đọc cùng một file trong mỗi phép đối chiếu. [Danh mục dữ liệu SPMF](https://www.philippe-fournier-viger.com/spmf/datasets.php) · [Thông tin và SHA-256 của file](stats/benchmark_datasets.csv)

**Bảng 1. Đặc điểm các bộ dữ liệu.**

| Dữ liệu | Giao dịch | Item khác nhau | Item/giao dịch | Mật độ |
|---|---:|---:|---:|---:|
| Chess | 3.196 | 75 | 37,00 | 49,33% |
| Mushroom | 8.416 | 119 | 23,00 | 19,33% |
| Retail | 88.162 | 16.470 | 10,31 | 0,06% |
| T10I4D100K | 100.000 | 870 | 10,10 | 1,16% |
| Accidents | 340.183 | 468 | 33,81 | 7,22% |

Mật độ bằng số item trung bình mỗi giao dịch chia cho số item khác nhau. Số liệu chính thức đo trên Apple M1, RAM 16 GiB, Julia 1.11.4 với một luồng và Temurin Java 25.0.5. Mỗi cấu hình chạy 5 lượt. Biểu đồ thời gian thể hiện trung vị với thanh sai số từ tứ phân vị thứ nhất đến thứ ba. [Cấu hình máy và phiên bản](stats/benchmark_environment.txt) · [CSV tổng hợp](stats/benchmark.csv) · [CSV từng lượt](stats/benchmark_runs.csv)

- **Thời gian theo `minsup`.** Đo thời gian thực từ khi gọi CLI đến khi tiến trình kết thúc. Phạm vi gồm khởi động, biên dịch khi chạy, đọc dữ liệu, khai thác và ghi kết quả. Julia và SPMF chạy xen kẽ, đổi thứ tự giữa các lượt.
- **Bộ nhớ đỉnh.** Với mỗi lượt, khởi động tiến trình Julia riêng, làm nóng trên dữ liệu nhỏ rồi nạp dữ liệu benchmark. RSS đỉnh tính cho toàn bộ tiến trình, bao gồm Julia và dữ liệu đã nạp. Biểu đồ dùng trung vị của 5 giá trị đỉnh. Bảng 3 ghi thêm giá trị đỉnh cao nhất quan sát được.
- **Scalability và chiều dài giao dịch.** Làm nóng Julia, chuẩn bị dữ liệu trong bộ nhớ và chỉ đo thời gian khai thác. Cả hai thí nghiệm dùng bản Julia tối ưu và seed 42.

## Tính đúng đắn

Sau các lượt đo của mỗi cấu hình, chương trình chuẩn hoá thứ tự item và đối chiếu từng cặp (tập phổ biến, support tuyệt đối) trong đầu ra cuối của Julia và SPMF. Bản Julia tối ưu khớp 100% ở cả 20 cấu hình. Bản cơ bản cũng khớp 100% tại bốn ngưỡng dùng để đo bộ nhớ. Các phép đối chiếu ghi nhận 0 tập thiếu, 0 tập thừa và 0 giá trị support sai. [Bảng kiểm tra từng cấu hình](stats/benchmark_correctness.csv)

## Thời gian và số tập phổ biến theo minsup

SPMF có trung vị thời gian CLI thấp hơn ở 18/20 cấu hình. Hình 1 cho thấy trên Chess và Mushroom, thời gian CLI của Julia giữ quanh 1,8–1,9 giây trong khi SPMF đo khoảng 0,18–0,28 giây. Chi phí khởi động và biên dịch khi chạy có thể che mức thay đổi của thời gian khai thác. Trên Retail, SPMF có trung vị thấp hơn Julia ở năm ngưỡng, nhưng khoảng cách thu hẹp ở 0,3%. Trên T10I4D100K ở 0,4%, trung vị của Julia và SPMF lần lượt là 3,06 và 3,33 giây. Khoảng tứ phân vị của hai bản giao nhau ở mức này. Các kết quả đo được mô tả hiệu năng của hai CLI trong phạm vi đã nêu.

![Thời gian CLI của Julia và SPMF theo minsup](figures/time_vs_minsup.png)

**Hình 1.** Thời gian CLI theo `minsup` của Julia tối ưu và SPMF. Vạch đứng đi từ tứ phân vị thứ nhất đến thứ ba. [Bản PDF](figures/time_vs_minsup.pdf)

Hình 2 và Bảng 2 cho thấy số tập phổ biến tăng khi giảm `minsup`. Bổ sung các item và tập ứng viên vượt ngưỡng làm tăng không gian tìm kiếm của cây liệt kê. Các bộ dày Chess và Mushroom sinh nhiều tập hơn các bộ thưa tại các dải ngưỡng đã khảo sát. Dải `minsup` khác nhau giữa các bộ. Mức tăng của đầu ra cũng phụ thuộc vào phân bố số lần các item xuất hiện cùng nhau. [Bài báo negFIN, mục 4–5](https://doi.org/10.1016/j.eswa.2018.03.041)

![Số tập phổ biến theo minsup cho bốn bộ dữ liệu](figures/itemsets_vs_minsup.png)

**Hình 2.** Số tập phổ biến theo `minsup`. Hai cài đặt cho cùng số lượng tại mọi ngưỡng. [Bản PDF](figures/itemsets_vs_minsup.pdf)

**Bảng 2. Số tập phổ biến tại hai đầu của dải khảo sát.**

| Dữ liệu | minsup cao → thấp | Số tập phổ biến ở hai ngưỡng |
|---|---:|---:|
| Chess | 80% → 65% | 8.227 → 111.239 |
| Mushroom | 40% → 15% | 505 → 99.071 |
| Retail | 1% → 0,3% | 159 → 1.393 |
| T10I4D100K | 1,25% → 0,3% | 310 → 4.552 |

## Bộ nhớ đỉnh

Hình 3 và Bảng 3 cho thấy mức giảm rõ nhất trên T10I4D100K (29,2%) và Retail (21,0%) theo trung vị RSS đỉnh. Mức giảm nhỏ hơn trên Mushroom và Chess. Kết quả trên hai bộ thưa phù hợp với việc bản tối ưu tỉa sớm khi tổng support bị mất vượt giới hạn và tái sử dụng vùng nhớ khi lọc giao dịch và duyệt NegNodeset. Phép đo này ghi nhận tác động chung của các tối ưu đó. [Vòng tỉa và vùng nhớ tái sử dụng](../src/algorithm/negfin_optimized.jl)

![Bộ nhớ đỉnh của hai bản Julia ở ngưỡng giữa](figures/peak_memory.png)

**Hình 3.** Trung vị RSS đỉnh qua 5 tiến trình mỗi phiên bản tại `minsup` giữa của từng bộ dữ liệu. [Bản PDF](figures/peak_memory.pdf)

**Bảng 3. Bộ nhớ đỉnh, tính bằng MiB.**

| Dữ liệu | minsup | Cơ bản (trung vị / cao nhất) | Tối ưu (trung vị / cao nhất) |
|---|---:|---:|---:|
| Chess | 70% | 278,5 / 278,6 | 277,8 / 278,5 |
| Mushroom | 20% | 282,2 / 282,3 | 275,6 / 276,2 |
| Retail | 0,5% | 401,2 / 403,9 | 316,8 / 317,3 |
| T10I4D100K | 0,5% | 935,9 / 955,9 | 662,8 / 663,3 |

## Khả năng mở rộng trên Accidents

Lấy mẫu lồng nhau ở 10%, 25%, 50%, 75% và 100% số giao dịch, giữ `minsup` ở 60%. Trung vị lần lượt là 0,116, 0,299, 0,466, 0,674 và 0,846 giây. Hình 4 cho thấy thời gian tăng đều và tương đối gần đường tỷ lệ thuận, nhưng 10 lần số giao dịch chỉ làm thời gian tăng khoảng 7,3 lần giữa hai đầu dải. Mốc 25% có khoảng tứ phân vị khá rộng, từ 0,297 đến 0,575 giây. Chi phí quét và dựng BMC-tree tăng khi có nhiều giao dịch hơn, đồng thời kích thước cây còn phụ thuộc vào khả năng chia sẻ tiền tố. Số tập phổ biến quanh 2.100 trên toàn dải, nên phần tăng thời gian chủ yếu đi kèm việc xử lý đầu vào lớn hơn trong phép đo này.

![Khả năng mở rộng trên Accidents](figures/scalability_time.png)

**Hình 4.** Thời gian khai thác trên Accidents theo số giao dịch. Đường đứt là đường tỷ lệ thuận đi qua mốc 100%. [Bản PDF](figures/scalability_time.pdf)

## Ảnh hưởng của độ dài giao dịch

Sinh 20.000 giao dịch từ cùng tập 128 item. Mỗi giao dịch có một hoán vị ngẫu nhiên theo seed 42. Các mẫu độ dài 5, 10, 15, 20 và 25 lấy lần lượt từng tiền tố của cùng hoán vị. Ngưỡng 2,5% tương ứng ít nhất 500 giao dịch. Hình 5 cho thấy thời gian tăng từ 0,034 lên 0,305 giây khi độ dài tăng từ 5 đến 15 dù số tập đầu ra vẫn là 128. Giao dịch dài hơn có nhiều item để quét, sắp và chèn theo đường đi của BMC-tree, đồng thời làm thay đổi chi phí duyệt NegNodeset. Ở độ dài 25, thời gian đạt 4,265 giây cùng với 8.256 tập đầu ra. Tác động lúc này gồm cả chi phí xử lý giao dịch và chi phí duyệt, sinh thêm tập phổ biến.

Với lấy mẫu đều không hoàn lại, support kỳ vọng của một cặp là `N × L(L−1)/(128×127)`, với `N` là số giao dịch và `L` là độ dài. Kỳ vọng tăng từ khoảng 468 ở `L=20` lên 738 ở `L=25`, vượt qua ngưỡng 500. Điều này giải thích vì sao nhiều cặp cùng vượt ngưỡng khi giao dịch dài thêm.

![Thời gian và số tập theo chiều dài giao dịch](figures/transaction_length.png)

**Hình 5.** Ảnh hưởng của số item mỗi giao dịch đối với thời gian khai thác và số tập phổ biến. [Bản PDF](figures/transaction_length.pdf)

## Hai hướng tối ưu tiếp theo

1. **Lưu nút BMC-tree trong mảng và liên kết bằng chỉ số.** Thử giảm chi phí của đối tượng nút và `Dict` riêng cho từng nút. Trên Retail và T10I4D100K, đo số nút, thời gian dựng cây và RSS đỉnh để kiểm tra tác động. [Cấu trúc nút hiện tại](../src/structures.jl#L14)
2. **Sinh tập con theo nhu cầu khi xuất kết quả.** Duyệt từng tập từ nhóm item có cùng support để giảm số vector trung gian của `all_subsets` và `fis_n`. Thử trên Chess và Mushroom ở ngưỡng thấp, đo thời gian và RAM đỉnh rồi đối chiếu toàn bộ tập cùng support với SPMF. [Bước sinh tập phổ biến](../src/algorithm/negfin.jl#L130)

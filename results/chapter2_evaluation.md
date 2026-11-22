# Chương 2 — Thực nghiệm và đánh giá negFIN

## Dữ liệu và phương pháp đo

Bốn bộ dữ liệu dùng để đối chiếu với SPMF và đo hiệu năng theo `minsup` là Chess, Mushroom, Retail và T10I4D100K. Accidents dùng riêng cho thí nghiệm scalability (khả năng mở rộng). Bảng 1 mô tả các file thực tế trong repo. Bản Mushroom của SPMF có 8.416 giao dịch, trong khi bảng của đề bài ghi 8.124. Cả hai chương trình đọc cùng một file trong mỗi phép đối chiếu. [Danh mục dữ liệu SPMF](https://www.philippe-fournier-viger.com/spmf/datasets.php) · [Thông tin và SHA-256 của file](stats/benchmark_datasets.csv)

**Bảng 1. Đặc điểm các bộ dữ liệu.**

| Dữ liệu | Giao dịch | Item khác nhau | Item/giao dịch | Mật độ |
|---|---:|---:|---:|---:|
| Chess | 3.196 | 75 | 37,00 | 49,33% |
| Mushroom | 8.416 | 119 | 23,00 | 19,33% |
| Retail | 88.162 | 16.470 | 10,31 | 0,06% |
| T10I4D100K | 100.000 | 870 | 10,10 | 1,16% |
| Accidents | 340.183 | 468 | 33,81 | 7,22% |

Mật độ bằng số item trung bình mỗi giao dịch chia cho số item khác nhau. Số liệu chính thức đo trên Apple M1, RAM 16 GiB, Julia 1.11.4 với một luồng và Temurin Java 25.0.5. Mỗi cấu hình chạy 5 lượt. Biểu đồ thời gian thể hiện trung vị với thanh sai số từ tứ phân vị thứ nhất đến thứ ba. [Cấu hình máy và phiên bản](stats/benchmark_environment.txt) · [CSV tổng hợp](stats/benchmark.csv) · [CSV từng lượt](stats/benchmark_runs.csv)

- **CLI runtime theo `minsup`.** Đo thời gian thực từ khi gọi CLI đến khi tiến trình kết thúc. Phạm vi gồm khởi động, biên dịch khi chạy, đọc dữ liệu, khai thác và ghi kết quả. Julia và SPMF chạy xen kẽ, đổi thứ tự giữa các lượt.
- **Peak memory.** Với mỗi lượt, khởi động tiến trình Julia riêng, chạy warm-up (làm nóng) trên dữ liệu nhỏ rồi nạp dữ liệu benchmark. Peak RSS là giá trị RSS (Resident Set Size, lượng bộ nhớ của tiến trình đang nằm trong RAM) cao nhất trong một lượt, bao gồm Julia và dữ liệu đã nạp. Biểu đồ dùng trung vị của 5 giá trị peak RSS. Bảng 3 ghi thêm giá trị cao nhất quan sát được.
- **Scalability và average transaction length (độ dài giao dịch trung bình).** Chạy warm-up, chuẩn bị dữ liệu trong bộ nhớ và chỉ đo mining runtime (thời gian khai thác). Cả hai thí nghiệm dùng bản Julia tối ưu và seed 42.

Để giải thích các đồ thị, một lượt chạy chẩn đoán trên cùng dữ liệu, cấu hình và seed đếm thêm số nút BMC-tree (bỏ nút gốc), số ứng viên được xét và số lượt đọc N-info trong vòng kiểm tra bitmap. Một N-info có thể được đọc ở nhiều ứng viên. Các bộ đếm mô tả khối lượng công việc bên trong negFIN. Số liệu thời gian và RSS trên đồ thị dùng các lượt đo trong CSV. [Dựng BMC-tree và liệt kê ứng viên](../src/algorithm/negfin.jl) · [Vòng duyệt N-info](../src/algorithm/negfin_optimized.jl)

## Correctness

Sau các lượt đo của mỗi cấu hình, chương trình chuẩn hoá thứ tự item và đối chiếu từng cặp (frequent itemset, support count), tức mỗi tập phổ biến và số giao dịch chứa tập đó, trong đầu ra cuối của Julia và SPMF. Bản Julia tối ưu khớp 100% ở cả 20 cấu hình. Bản cơ bản cũng khớp 100% tại bốn ngưỡng dùng để đo peak memory. Mọi phép đối chiếu ghi nhận 0 tập thiếu, 0 tập thừa và 0 giá trị support sai. Vì các bản hoàn thành cùng công việc về đầu ra, có thể diễn giải chênh lệch thời gian và RAM như chênh lệch giữa các cài đặt trong những cấu hình đã kiểm chứng. [Bảng kiểm tra từng cấu hình](stats/benchmark_correctness.csv)

## Runtime và số frequent itemset theo minsup

SPMF có trung vị CLI runtime thấp hơn ở 17/20 cấu hình. Trên Chess và Mushroom, đường Julia khá phẳng dù đầu ra tăng mạnh. Tại ngưỡng giữa, lần đo hàm khai thác sau warm-up tương ứng chỉ mất khoảng 47 và 51 ms, trong khi CLI mất khoảng 1,92 và 1,84 giây. Chênh lệch giữa hai phạm vi đo cho thấy CLI runtime trên các bộ nhỏ nhạy với chi phí gọi chương trình, gồm khởi động, biên dịch khi chạy và I/O. Mỗi thành phần này chưa được định thời riêng. Kết quả ủng hộ chọn SPMF khi mục tiêu là hoàn thành một lần gọi CLI trên Chess hoặc Mushroom ở dải ngưỡng đã thử.

Ở các dataset sparse (thưa), hạ `minsup` có thể làm khối lượng xử lý bên trong tăng mạnh dù file kết quả còn nhỏ. Trên T10I4D100K, từ 1,25% xuống 0,3%, số item vượt ngưỡng tăng từ 309 lên 692 và số lượt đọc N-info tăng từ 19,55 lên 120,92 triệu. Khi có thêm item phổ biến, BMC-tree giữ nhiều item hơn và có thêm nhiều cặp để xét ở mức đầu. Với một tập cha có support cố định, hạ ngưỡng cũng cho phép mất thêm support trước khi dừng tỉa. Một ứng viên vẫn có thể tốn nhiều lượt đọc rồi bị loại, nên số tập xuất ra chỉ phản ánh một phần công việc.

Ở dải thấp của T10I4D100K (0,5%, 0,4% và 0,3%), Julia có trung vị CLI thấp hơn SPMF. Ví dụ, ở 0,4%, hai trung vị lần lượt là 3,06 và 3,30 giây. Trên Retail, SPMF vẫn có trung vị thấp hơn ở cả năm ngưỡng, dù khoảng cách giảm từ 1,52 giây ở 1% còn 0,70 giây ở 0,3%. Lựa chọn cài đặt vì thế phụ thuộc vào bộ dữ liệu, ngưỡng và cách gọi chương trình. Đây là phép so sánh CLI runtime của hai bản trong các cấu hình đã đo. [CSV tổng hợp](stats/benchmark.csv) · [Bài báo negFIN, mục 4–5](https://doi.org/10.1016/j.eswa.2018.03.041)

![CLI runtime của Julia và SPMF theo minsup](figures/time_vs_minsup.png)

**Hình 1.** CLI runtime theo `minsup` của Julia `optimized` và SPMF. Vạch đứng đi từ tứ phân vị thứ nhất đến thứ ba. [Bản PDF](figures/time_vs_minsup.pdf)

Vì support của mỗi tập được xác định từ dữ liệu, hạ ngưỡng giữ lại mọi tập đã phổ biến và bổ sung các tập vừa vượt ngưỡng. Mức tăng phụ thuộc vào số item thường xuất hiện cùng nhau. Khi thêm một item mà support vẫn bằng support của tập cha, negFIN có thể sinh các tổ hợp chứa item đó thông qua cơ chế tương đương support (promotion). Nhiều item đồng xuất hiện thường xuyên vì thế có thể làm đầu ra tăng rất nhanh, kéo theo chi phí tạo, lưu và ghi các tập dài.

Dấu hiệu rõ nhất nằm ở độ dài của tập đầu ra. Tại đầu thấp của từng dải khảo sát, khoảng 98% tập của Chess và 97% tập của Mushroom có ít nhất bốn item, so với khoảng 3,5% của Retail. Hai dataset dense (dày) tạo nhiều mẫu đồng xuất hiện dài ở các ngưỡng đã chọn. Retail có tới 16.470 item, nhưng số lượng item khác nhau lớn vẫn có thể đi cùng ít tập dài nếu chúng hiếm khi xuất hiện cùng nhau. Hình 2 và Bảng 2 vì thế thể hiện độ nhạy theo `minsup` của từng bộ dữ liệu. Các dải `minsup` khác nhau giữa các bộ. [Cơ chế promotion trong bài báo negFIN, mục 4](https://doi.org/10.1016/j.eswa.2018.03.041)

![Số frequent itemset theo minsup cho bốn bộ dữ liệu](figures/itemsets_vs_minsup.png)

**Hình 2.** Số frequent itemset theo `minsup`. Hai cài đặt cho cùng số lượng tại mọi ngưỡng. [Bản PDF](figures/itemsets_vs_minsup.pdf)

**Bảng 2. Số frequent itemset tại hai đầu của dải khảo sát.**

| Dữ liệu | minsup cao → thấp | Số frequent itemset ở hai ngưỡng |
|---|---:|---:|
| Chess | 80% → 65% | 8.227 → 111.239 |
| Mushroom | 40% → 15% | 505 → 99.071 |
| Retail | 1% → 0,3% | 159 → 1.393 |
| T10I4D100K | 1,25% → 0,3% | 310 → 4.552 |

## Peak memory

Hai bản Julia trả cùng các frequent itemset tại các ngưỡng ở Bảng 3. Chênh lệch peak RSS vì thế gắn với cách xử lý và lưu dữ liệu trong quá trình khai thác. T10I4D100K và Retail có mức giảm tương ứng khoảng 27,2% và 20,8%. Tại các ngưỡng đo peak memory, BMC-tree có 646.074 nút trên T10I4D100K và 106.293 trên Retail, so với 2.167 trên Chess. Trên hai dataset sparse này, early pruning (dừng duyệt khi ứng viên chắc chắn bị loại) được kích hoạt ở hơn 98% ứng viên đã xét vì lượng support bị mất vượt giới hạn. Dừng sớm giảm phần NegNodeset tạm phải xây cho ứng viên bị loại. Buffer reuse (tái sử dụng vùng nhớ tạm) còn giảm việc cấp phát lặp khi lọc từng giao dịch và khi chuyển sang ứng viên kế tiếp. [Early pruning và buffer reuse](../src/algorithm/negfin_optimized.jl)

Trên Chess, peak RSS gần như giữ nguyên. Cây nhỏ nên chi phí bộ nhớ tiết kiệm được trong khâu xây dựng và duyệt có ít dư địa để làm thay đổi đỉnh của cả tiến trình. RSS còn bao gồm Julia, dữ liệu đã nạp và các tập kết quả vẫn được giữ trong bộ nhớ. Do hai kỹ thuật được áp dụng đồng thời, Hình 3 thể hiện lợi ích kết hợp của chúng tại một ngưỡng mỗi bộ. Muốn định lượng đóng góp của từng kỹ thuật cần đo từng bước tối ưu riêng.

![Peak memory của hai bản Julia ở ngưỡng giữa](figures/peak_memory.png)

**Hình 3.** Trung vị peak RSS qua 5 tiến trình mỗi phiên bản tại `minsup` giữa của từng bộ dữ liệu. [Bản PDF](figures/peak_memory.pdf)

**Bảng 3. Peak RSS, tính bằng MiB.**

| Dữ liệu | minsup | `basic` (trung vị / cao nhất) | `optimized` (trung vị / cao nhất) |
|---|---:|---:|---:|
| Chess | 70% | 268,1 / 278,3 | 267,3 / 276,4 |
| Mushroom | 20% | 282,3 / 283,2 | 275,2 / 276,1 |
| Retail | 0,5% | 399,4 / 401,8 | 316,4 / 318,5 |
| T10I4D100K | 0,5% | 909,9 / 918,5 | 662,1 / 662,5 |

## Scalability trên Accidents

Lấy mẫu lồng nhau ở 10%, 25%, 50%, 75% và 100% số giao dịch, giữ `minsup` ở 60%. Trung vị thời gian lần lượt là 0,063, 0,147, 0,279, 0,461 và 0,572 giây. Giữa hai đầu dải, số giao dịch tăng khoảng 10 lần và thời gian tăng khoảng 9,1 lần. Ở mức này, dùng gần tỉ lệ thuận với số giao dịch là một ước lượng thực tế cho thời gian khai thác Accidents.

Cả năm tập con đều có 21 item phổ biến. Số tập đầu ra chỉ dao động từ 2.074 đến 2.222. Trong khi số lần xuất hiện của các item vượt ngưỡng sau khi lọc tăng gần 10 lần, số nút BMC-tree tăng khoảng 2,7 lần, từ 15.624 lên 41.554. Mỗi giao dịch thêm vào vẫn phải đi qua các nút trên đường dẫn của nó để cập nhật bộ đếm. Khi nhiều giao dịch chung tiền tố, lần chèn sau tái sử dụng các nút đã tồn tại. Điều này giải thích vì sao việc xử lý đầu vào tăng gần theo kích thước dữ liệu, còn số nút của cây tăng chậm hơn và đầu ra dao động trong một khoảng hẹp. Kết luận áp dụng cho các tập con Accidents ở ngưỡng 60%. Trên dữ liệu có ít tiền tố chung hoặc nhiều tập mới vượt ngưỡng khi thêm giao dịch, đường thời gian có thể khác.

![Scalability trên Accidents](figures/scalability_time.png)

**Hình 4.** Mining runtime trên Accidents theo số giao dịch. Đường đứt là đường tỷ lệ thuận đi qua mốc 100%. [Bản PDF](figures/scalability_time.pdf)

## Average transaction length

Tạo synthetic data (dữ liệu tổng hợp) gồm 20.000 giao dịch từ cùng tập 128 item. Mỗi giao dịch có một hoán vị ngẫu nhiên theo seed 42. Các cấu hình độ dài 5, 10, 15, 20 và 25 lấy các tiền tố tương ứng của cùng hoán vị. Ngưỡng 2,5% yêu cầu support ít nhất 500 giao dịch, như nhau ở cả năm cấu hình.

Từ 5 đến 15 item, đầu ra giữ nguyên 128 tập một phần tử. Cả hai cấu hình xét 8.128 cặp ứng viên và đều loại hết các cặp. Tuy vậy, số nút BMC-tree tăng từ 62.154 lên 245.937, số lượt đọc N-info tăng từ 1,83 lên 16,06 triệu và thời gian tăng từ 0,025 lên 0,219 giây. Giao dịch dài hơn đòi hỏi xử lý thêm item trong lúc dựng cây. Danh sách dùng để tính support cho cùng số ứng viên cũng lớn hơn và vòng duyệt thực hiện nhiều lần kiểm bitmap hơn. Đây là bằng chứng cụ thể cho thấy transaction length ảnh hưởng đến mining runtime ngay cả khi số tập cần trả về giữ nguyên.

Từ 20 đến 25 item, thời gian tăng từ 0,356 lên 3,066 giây. Với lấy mẫu đều không hoàn lại, support kỳ vọng của một cặp là `N × L(L−1)/(128×127)`, với `N` là số giao dịch và `L` là độ dài. Kỳ vọng tăng từ khoảng 468 ở `L=20` lên 738 ở `L=25`, vượt qua ngưỡng 500. Số cặp phổ biến thực tế vì thế tăng từ 588 lên 8.128. Ở độ dài 25, việc mở rộng từ các cặp khiến thuật toán xét thêm 341.376 bộ ba, dù tất cả đều dưới ngưỡng. Bước nhảy trên đồ thị phản ánh cả chi phí xử lý giao dịch dài hơn lẫn phần tìm kiếm mở ra khi nhiều cặp vượt ngưỡng. Trong thực tế, tác động này phụ thuộc vào phân bố đồng xuất hiện và ngưỡng đặt trước. [Số liệu thời gian và đầu ra](stats/benchmark.csv)

![Mining runtime và số frequent itemset theo transaction length](figures/transaction_length.png)

**Hình 5.** Ảnh hưởng của average transaction length đến mining runtime và số frequent itemset. [Bản PDF](figures/transaction_length.pdf)

## Hai hướng tối ưu tiếp theo

1. **Lưu nút BMC-tree trong mảng và liên kết bằng chỉ số.** Thử giảm chi phí của đối tượng nút và `Dict` riêng cho từng nút. Trên Retail và T10I4D100K, đo số nút, thời gian dựng cây và peak RSS để kiểm tra tác động. [Cấu trúc nút hiện tại](../src/structures.jl#L14)
2. **Sinh tập con theo nhu cầu khi xuất kết quả.** Duyệt từng tập từ nhóm item có cùng support để giảm số vector trung gian của `all_subsets` và `fis_n`. Thử trên Chess và Mushroom ở ngưỡng thấp, đo thời gian và peak RSS rồi đối chiếu toàn bộ tập cùng support với SPMF. [Bước sinh tập phổ biến](../src/algorithm/negfin.jl#L134)


### Đo bổ sung bản Compact

Bản `compact` kết hợp cả hai hướng. Nó dùng một bảng cạnh chung trong lúc dựng BMC-tree, giữ count và bitmap trong các vector liên tục, rồi sinh từng tập từ các item có cùng support. CLI `--compact` ghi từng tập ngay sau khi sinh. [Mã bản Compact](../src/algorithm/negfin_compact.jl)

Bảng 4 đo API thu kết quả vào vector của `optimized` và `compact` trên Apple M1, Julia 1.11.4, một luồng. Mỗi cặp bộ dữ liệu và phiên bản chạy trong tiến trình riêng, làm nóng trước rồi lấy trung vị 5 lượt khai thác. Tổng cấp phát tính theo lượt có thời gian trung vị. Peak RSS là mức cao nhất của cả tiến trình. Các hình chính ở trên sử dụng bản `optimized` khi đối chiếu với SPMF.

**Bảng 4. So sánh optimized → compact.**

| Dữ liệu | minsup | Runtime (ms) | Tổng cấp phát (MiB) | Peak RSS (MiB) |
|---|---:|---:|---:|---:|
| Chess | 65% | 35,2 → 17,8 | 76,5 → 39,0 | 292,9 → 286,1 |
| Mushroom | 15% | 37,5 → 17,8 | 61,4 → 29,7 | 292,8 → 286,9 |
| Retail | 0,5% | 124,2 → 63,0 | 132,2 → 97,8 | 335,5 → 313,7 |
| T10I4D100K | 0,5% | 847,5 → 327,6 | 501,3 → 318,0 | 766,6 → 475,1 |

Ở Chess và Mushroom, tổng cấp phát giảm khoảng một nửa, trong khi peak RSS chỉ giảm khoảng 6–7 MiB. Hai bộ này có nhiều tập đầu ra. Việc bỏ các danh sách tổ hợp trung gian làm giảm lượng bộ nhớ được cấp phát cộng dồn, còn API trong phép đo vẫn giữ vector kết quả hoàn chỉnh. Trên T10I4D100K, bản Compact giảm khoảng 292 MiB peak RSS với cùng 1.073 tập đầu ra. Với hơn 646.000 nút ở ngưỡng này, việc lưu các nút và bitmap liền nhau là một giải thích phù hợp cho mức giảm lớn trên bộ dữ liệu đó. Bảng 4 đo tác động chung của cả hai thay đổi, nên việc so sánh các bản chỉ bật một kỹ thuật sẽ cần thiết để định lượng phần đóng góp riêng.

Bản `compact` khớp từng tập và support với SPMF trên bảy bộ dữ liệu ở ngưỡng kiểm thử của mỗi bộ. Khi chạy CLI trên Chess ở 65%, cả hai bản ghi cùng nội dung cho 111.239 tập. [Bảng kiểm tra với SPMF](spmf_comparison.md)

Để lặp lại một cấu hình, thay tên file dữ liệu và ngưỡng trong hai lệnh sau. Ngưỡng ở đây viết dưới dạng tỷ lệ.

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl --worker optimization optimized chess 0.65 1.0
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl --worker optimization compact chess 0.65 1.0
```

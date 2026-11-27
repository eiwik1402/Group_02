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

Mật độ bằng số item trung bình mỗi giao dịch chia cho số item khác nhau. Các phép đo chạy trên Apple M1, RAM 16 GiB, Julia 1.11.4 với một luồng và Temurin Java 25.0.5. Thời gian theo `minsup` dùng 10 lượt hợp lệ và báo trung bình số học cùng độ lệch chuẩn mẫu. Các thí nghiệm RAM đỉnh, scalability và độ dài giao dịch dùng 5 lượt mỗi cấu hình và báo trung vị cùng hai tứ phân vị. [Môi trường đo](stats/benchmark_environment.txt) · [CSV tổng hợp](stats/benchmark.csv) · [Số đo từng lượt](stats/benchmark_runs.csv)

- **Thời gian chạy theo `minsup`.** Mỗi cấu hình giữ một tiến trình Julia và một JVM sống qua nhiều lượt, luân phiên bên chạy trước. Mỗi lượt đo đọc dữ liệu, khai thác và ghi kết quả, với cơ chế GC mặc định. Sau ít nhất 8 cặp làm nóng và 3 cặp liên tiếp có bộ đếm JIT giữ nguyên, chương trình thu 10 cặp hợp lệ. Cặp hợp lệ có bộ đếm thời gian biên dịch giữ nguyên ở cả hai bên trong khoảng đo. Bộ đếm của JVM có độ phân giải mili giây. [Mã benchmark](../tests/benchmark.py)
- **Peak memory.** Với mỗi lượt, khởi động tiến trình Julia riêng, chạy warm-up (làm nóng) trên dữ liệu nhỏ rồi nạp dữ liệu benchmark. Peak RSS là giá trị RSS (Resident Set Size, lượng bộ nhớ của tiến trình đang nằm trong RAM) cao nhất trong một lượt, bao gồm Julia và dữ liệu đã nạp. Biểu đồ dùng trung vị của 5 giá trị peak RSS. Bảng 5 ghi thêm giá trị cao nhất quan sát được.
- **Scalability và average transaction length (độ dài giao dịch trung bình).** Chạy warm-up, chuẩn bị dữ liệu trong bộ nhớ và chỉ đo mining runtime (thời gian khai thác). Cả hai thí nghiệm dùng bản Julia tối ưu và seed 42.

Để giải thích các đồ thị, một lượt chạy chẩn đoán trên cùng dữ liệu, cấu hình và seed đếm thêm số nút BMC-tree (bỏ nút gốc), số ứng viên được xét và số lượt đọc N-info trong vòng kiểm tra bitmap. Một N-info có thể được đọc ở nhiều ứng viên. Các bộ đếm mô tả khối lượng công việc bên trong negFIN. Số liệu thời gian và RSS trên đồ thị dùng các lượt đo trong CSV. [Dựng BMC-tree và liệt kê ứng viên](../src/algorithm/negfin.jl) · [Vòng duyệt N-info](../src/algorithm/negfin_optimized.jl)

CSV chẩn đoán và biểu đồ thời gian nội bộ đã lưu lấy từ lần đo chẩn đoán trước. Khi chạy lại benchmark, biểu đồ này dùng trung vị và hai tứ phân vị của các cặp đo sau warm-up cho thời gian đọc, khai thác và ghi. Thời gian chỉ khai thác của Julia vẫn được đo riêng trên dữ liệu đã nạp.

## Phân tích độ phức tạp

Phần này nêu các thành phần chi phí của cài đặt để các mục thực nghiệm sau dẫn chiếu lại. Ký hiệu: `n` số giao dịch, `L` độ dài giao dịch trung bình, `m` số item phổ biến, `w = ⌈m/64⌉` số word của một bitmap, `|BMC|` số nút BMC-tree, `F` tập các frequent itemset.

- **Dựng BMC-tree (Algorithm 1).** Hai lượt quét: đếm support `O(nL)`, rồi lọc, sắp xếp và chèn từng giao dịch `O(nL log L)`. Mỗi nút mới sao chép bitmap của nút cha, tốn `O(|BMC|·w)` thời gian và bộ nhớ. `|BMC| ≤ nL`, và nhỏ hơn nhiều khi các giao dịch chung tiền tố.
- **Tính support của ứng viên (Algorithm 4).** Theo Property 6–8, support của `iP` bằng `support(P)` trừ tổng count trong NegNodeset. Chi phí mỗi ứng viên tỉ lệ với độ dài danh sách nguồn: Nodeset của item ở mức 1, NegNodeset của nút anh em ở mức sâu hơn (Property 7). Mỗi phần tử chỉ cần một phép đọc bit `O(1)` nhờ bitmap-code. Tổng chi phí xấp xỉ tổng độ dài danh sách nguồn trên mọi ứng viên, chính là bộ đếm "lượt đọc N-info" dùng trong các mục sau. Tỉa sớm cắt mỗi lượt duyệt tại điểm tổng count vượt `support(P) − minsup_count`.
- **Số ứng viên.** Mỗi nút phổ biến xét mọi nút anh em bên phải, nên số ứng viên cỡ `O(|F|·m)` trong trường hợp xấu, kể cả các ứng viên cuối cùng bị loại.
- **Sinh đầu ra (promotion, Property 9).** Một nút có `k` item tương đương sinh `2^k` tập cùng support mà không cần tính lại support. Chi phí phần này bị chặn bởi kích thước đầu ra `O(Σ|X|)` với `X ∈ F`.

**Bảng 2. Thành phần chi phí chi phối trong từng thực nghiệm.**

| Thành phần | Tăng theo | Chi phối khi | Thực nghiệm minh hoạ |
|---|---|---|---|
| Dựng BMC-tree | `n`, `L` | Nhiều giao dịch, ít tập đầu ra | Scalability trên Accidents |
| Duyệt danh sách N-info | Số nút BMC-tree, số ứng viên | Dữ liệu thưa, `minsup` thấp; giao dịch dài | T10I4D100K, Retail; độ dài 5→15 |
| Bùng nổ ứng viên | Số cặp, bộ ba vượt ngưỡng | Ngưỡng vừa bị vượt | Độ dài 20→25 |
| Sinh và ghi đầu ra | Số tập đầu ra, độ dài tập | Dữ liệu dày, nhiều item tương đương | Chess, Mushroom |

Từ phân tích này có một hệ quả cần kiểm chứng: negFIN có lợi khi danh sách N-info ngắn nhờ chia sẻ tiền tố (dữ liệu dày), và tốn kém khi BMC-tree phân nhánh nhiều (dữ liệu thưa, giao dịch dài, ít tiền tố chung).

## Correctness

Benchmark chuẩn hoá thứ tự item và đối chiếu từng cặp (frequent itemset, support count) sau khi làm nóng và sau khi đo. Julia tối ưu khớp 100% với SPMF ở cả 20 cấu hình. Julia cơ bản cũng khớp 100% tại bốn ngưỡng giữa. Số tập và ngưỡng support tuyệt đối được kiểm tra ở mỗi lượt. CSV tổng hợp ghi SHA-256 của kết quả sau chuẩn hoá. [Bảng đối chiếu](stats/benchmark_correctness.csv) · [CSV tổng hợp](stats/benchmark.csv)

## Thời gian chạy và số frequent itemset theo minsup

### Thời gian chạy

SPMF có trung bình thấp hơn ở **11/20 cấu hình**, còn Julia thấp hơn ở **9/20 cấu hình**. SPMF nhanh hơn ở cả năm ngưỡng Chess (1,33–4,18 lần), cả năm ngưỡng Mushroom (1,32–3,10 lần) và Retail tại 1%. Julia nhanh hơn ở cả năm ngưỡng T10I4D100K (1,73–2,03 lần) và ở bốn ngưỡng Retail từ 0,75% xuống 0,3%. Tại Retail 0,75%, hai trung bình là 253,0 và 258,1 ms. Chênh lệch nhỏ hơn độ lệch chuẩn của cả hai bên.

Trong 290 cặp đo sau warm-up, 90 cặp có ghi nhận thêm thời gian JIT và 200 cặp được dùng để tính trung bình. Nếu tính cả các cặp có JIT, bên có trung bình thấp hơn vẫn giống nhau ở từng cấu hình trong lần đo này.

**Bảng 3.** Thời gian đọc, khai thác và ghi ở ngưỡng giữa của mỗi bộ dữ liệu, tính bằng ms. Mỗi ô ghi trung bình ± độ lệch chuẩn mẫu của 10 lượt hợp lệ.

| Dữ liệu | Minsup | Julia optimized (ms) | SPMF (ms) |
|---|---:|---:|---:|
| Chess | 70% | 61,0 ± 11,9 | 21,8 ± 3,5 |
| Mushroom | 20% | 73,9 ± 13,8 | 28,7 ± 0,7 |
| Retail | 0,5% | 291,5 ± 88,5 | 391,4 ± 73,7 |
| T10I4D100K | 0,5% | 1.230,1 ± 85,8 | 2.131,5 ± 162,1 |

Tái lập và vẽ lại bằng hai lệnh sau. File thống kê tổng hợp lưu trung bình và độ lệch chuẩn của từng phiên bản theo cấu hình. [CSV tổng hợp](stats/benchmark.csv) · [CSV từng lượt](stats/benchmark_runs.csv)

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl
python3 tests/plot_benchmark.py
```

![Thời gian đọc, khai thác và ghi sau warm-up theo minsup](figures/time_vs_minsup.png)

**Hình 1.** Trung bình số học và độ lệch chuẩn mẫu của 10 lượt hợp lệ sau warm-up. [Bản PDF](figures/time_vs_minsup.pdf)

Ở các dataset sparse (thưa), hạ `minsup` có thể làm khối lượng xử lý bên trong tăng mạnh dù file kết quả còn nhỏ. Trên T10I4D100K, từ 1,25% xuống 0,3%, số item vượt ngưỡng tăng từ 309 lên 692 và số lượt đọc N-info tăng từ 19,55 lên 120,92 triệu. Khi có thêm item phổ biến, BMC-tree giữ nhiều item hơn và có thêm nhiều cặp để xét ở mức đầu. Với một tập cha có support cố định, hạ ngưỡng cũng cho phép mất thêm support trước khi dừng tỉa. Một ứng viên vẫn có thể tốn nhiều lượt đọc rồi bị loại, nên số tập xuất ra chỉ phản ánh một phần công việc. Đây là thành phần thứ hai và thứ ba ở Bảng 2: chi phí tăng theo số ứng viên và độ dài danh sách, không theo `|F|`. [Bộ đếm chẩn đoán](stats/benchmark_diagnostics.csv)

### Số frequent itemset

Vì support của mỗi tập được xác định từ dữ liệu, hạ ngưỡng giữ lại mọi tập đã phổ biến và bổ sung các tập vừa vượt ngưỡng. Mức tăng phụ thuộc vào số item thường xuất hiện cùng nhau. Khi thêm một item mà support vẫn bằng support của tập cha, negFIN có thể sinh các tổ hợp chứa item đó thông qua cơ chế tương đương support (promotion). Nhiều item đồng xuất hiện thường xuyên vì thế có thể làm đầu ra tăng rất nhanh, kéo theo chi phí tạo, lưu và ghi các tập dài.

Dấu hiệu rõ nhất nằm ở độ dài của tập đầu ra. Tại đầu thấp của từng dải khảo sát, khoảng 98% tập của Chess và 97% tập của Mushroom có ít nhất bốn item, so với khoảng 3,5% của Retail. Hai dataset dense (dày) tạo nhiều mẫu đồng xuất hiện dài ở các ngưỡng đã chọn. Retail có tới 16.470 item, nhưng số lượng item khác nhau lớn vẫn có thể đi cùng ít tập dài nếu chúng hiếm khi xuất hiện cùng nhau. Hình 2 và Bảng 4 vì thế thể hiện độ nhạy theo `minsup` của từng bộ dữ liệu. Các dải `minsup` khác nhau giữa các bộ. [Cơ chế promotion trong bài báo negFIN, mục 4](https://doi.org/10.1016/j.eswa.2018.03.041)

![Số frequent itemset theo minsup cho bốn bộ dữ liệu](figures/itemsets_vs_minsup.png)

**Hình 2.** Số frequent itemset theo `minsup`. Hai cài đặt cho cùng số lượng tại mọi ngưỡng. [Bản PDF](figures/itemsets_vs_minsup.pdf)

**Bảng 4. Số frequent itemset tại hai đầu của dải khảo sát.**

| Dữ liệu | minsup cao → thấp | Số frequent itemset ở hai ngưỡng |
|---|---:|---:|
| Chess | 80% → 65% | 8.227 → 111.239 |
| Mushroom | 40% → 15% | 505 → 99.071 |
| Retail | 1% → 0,3% | 159 → 1.393 |
| T10I4D100K | 1,25% → 0,3% | 310 → 4.552 |

## Peak memory

Hai bản Julia trả cùng các frequent itemset tại các ngưỡng ở Bảng 5. Chênh lệch peak RSS vì thế gắn với cách xử lý và lưu dữ liệu trong quá trình khai thác. T10I4D100K và Retail có mức giảm tương ứng khoảng 27,2% và 20,8% trên tổng RSS. Con số này bị pha loãng vì RSS gồm cả runtime Julia và dữ liệu đã nạp. Nếu lấy Chess (cây chỉ 2.167 nút, khoảng 268 MiB) làm mức nền gần đúng của tiến trình, phần RAM do khai thác ước tính giảm từ khoảng 642 xuống 394 MiB trên T10I4D100K (−39%) và từ 131 xuống 48 MiB trên Retail (−63%). Tại các ngưỡng đo peak memory, BMC-tree có 646.074 nút trên T10I4D100K và 106.293 trên Retail, so với 2.167 trên Chess. Trên hai dataset sparse này, early pruning (dừng duyệt khi ứng viên chắc chắn bị loại) được kích hoạt ở hơn 98% ứng viên đã xét vì lượng support bị mất vượt giới hạn. Dừng sớm giảm phần NegNodeset tạm phải xây cho ứng viên bị loại. Buffer reuse (tái sử dụng vùng nhớ tạm) còn giảm việc cấp phát lặp khi lọc từng giao dịch và khi chuyển sang ứng viên kế tiếp. [Early pruning và buffer reuse](../src/algorithm/negfin_optimized.jl)

Trên Chess, peak RSS gần như giữ nguyên. Cây nhỏ nên chi phí bộ nhớ tiết kiệm được trong khâu xây dựng và duyệt có ít dư địa để làm thay đổi đỉnh của cả tiến trình. RSS còn bao gồm Julia, dữ liệu đã nạp và các tập kết quả vẫn được giữ trong bộ nhớ. Do hai kỹ thuật được áp dụng đồng thời, Hình 3 thể hiện lợi ích kết hợp của chúng tại một ngưỡng mỗi bộ. Đóng góp riêng của từng kỹ thuật được tách ở Chương 1 (Bảng 3) bằng một bản trung gian chỉ bật tỉa sớm: trên dữ liệu thưa, tỉa sớm chiếm phần lớn mức giảm; trên dữ liệu dày, phần giảm chủ yếu đến từ tái dùng buffer. [Chương 1](chapter1_implementation.md)

RAM đỉnh ở Bảng 5 thấp hơn số liệu của Chương 1 và Bảng 6 (ví dụ T10I4D100K `optimized`: 662 so với 766 MiB) do khác cách đo. Bảng 5 đo một lượt khai thác trong mỗi tiến trình; Chương 1 và Bảng 6 chạy 5 lượt trong cùng tiến trình, nên `maxrss` gồm cả vùng nhớ còn giữ từ các lượt trước. Chỉ nên so sánh giữa các số đo cùng phương pháp.

![Peak memory của hai bản Julia ở ngưỡng giữa](figures/peak_memory.png)

**Hình 3.** Trung vị peak RSS qua 5 tiến trình mỗi phiên bản tại `minsup` giữa của từng bộ dữ liệu. [Bản PDF](figures/peak_memory.pdf)

**Bảng 5. Peak RSS, tính bằng MiB.**

| Dữ liệu | minsup | `basic` (trung vị / cao nhất) | `optimized` (trung vị / cao nhất) |
|---|---:|---:|---:|
| Chess | 70% | 268,1 / 278,3 | 267,3 / 276,4 |
| Mushroom | 20% | 282,3 / 283,2 | 275,2 / 276,1 |
| Retail | 0,5% | 399,4 / 401,8 | 316,4 / 318,5 |
| T10I4D100K | 0,5% | 909,9 / 918,5 | 662,1 / 662,5 |

## Scalability trên Accidents

Lấy mẫu lồng nhau ở 10%, 25%, 50%, 75% và 100% số giao dịch, giữ `minsup` ở 60%. Trung vị thời gian lần lượt là 0,063, 0,147, 0,279, 0,461 và 0,572 giây. Giữa hai đầu dải, số giao dịch tăng khoảng 10 lần và thời gian tăng khoảng 9,1 lần. Xu hướng vì thế **gần tuyến tính**, và dùng tỉ lệ thuận với số giao dịch là một ước lượng thực tế cho thời gian khai thác Accidents.

Cả năm tập con đều có 21 item phổ biến. Số tập đầu ra chỉ dao động từ 2.074 đến 2.222. Trong khi số lần xuất hiện của các item vượt ngưỡng sau khi lọc tăng gần 10 lần, số nút BMC-tree tăng khoảng 2,7 lần, từ 15.624 lên 41.554. Mỗi giao dịch thêm vào vẫn phải đi qua các nút trên đường dẫn của nó để cập nhật bộ đếm. Khi nhiều giao dịch chung tiền tố, lần chèn sau tái sử dụng các nút đã tồn tại. Điều này giải thích vì sao việc xử lý đầu vào tăng gần theo kích thước dữ liệu, còn số nút của cây tăng chậm hơn và đầu ra dao động trong một khoảng hẹp. Kết luận áp dụng cho các tập con Accidents ở ngưỡng 60%. Theo Bảng 2, khi `m` và đầu ra gần như cố định thì phần duyệt N-info và sinh đầu ra gần như không đổi, còn phần dựng BMC-tree `O(nL log L)` tăng tuyến tính theo `n`; tổng thời gian vì thế tuyến tính. Đây là suy luận từ bộ đếm, vì thời gian dựng cây và thời gian khai thác chưa được đo tách riêng. Trên dữ liệu có ít tiền tố chung hoặc nhiều tập mới vượt ngưỡng khi thêm giao dịch, `|BMC|` và số ứng viên sẽ tăng theo, và đường thời gian có thể phi tuyến.

![Scalability trên Accidents](figures/scalability_time.png)

**Hình 4.** Mining runtime trên Accidents theo số giao dịch. Đường đứt là đường tỷ lệ thuận đi qua mốc 100%. [Bản PDF](figures/scalability_time.pdf)

## Average transaction length

Tạo synthetic data (dữ liệu tổng hợp) gồm 20.000 giao dịch từ cùng tập 128 item. Mỗi giao dịch có một hoán vị ngẫu nhiên theo seed 42. Các cấu hình độ dài 5, 10, 15, 20 và 25 lấy các tiền tố tương ứng của cùng hoán vị. Ngưỡng 2,5% yêu cầu support ít nhất 500 giao dịch, như nhau ở cả năm cấu hình.

Từ 5 đến 15 item, đầu ra giữ nguyên 128 tập một phần tử. Cả hai cấu hình xét 8.128 cặp ứng viên và đều loại hết các cặp. Tuy vậy, số nút BMC-tree tăng từ 62.154 lên 245.937, số lượt đọc N-info tăng từ 1,83 lên 16,06 triệu và thời gian tăng từ 0,025 lên 0,219 giây. Giao dịch dài hơn đòi hỏi xử lý thêm item trong lúc dựng cây. Danh sách dùng để tính support cho cùng số ứng viên cũng lớn hơn và vòng duyệt thực hiện nhiều lần kiểm bitmap hơn. Đây là bằng chứng cụ thể cho thấy transaction length ảnh hưởng đến mining runtime ngay cả khi số tập cần trả về giữ nguyên.

Từ 20 đến 25 item, thời gian tăng từ 0,356 lên 3,066 giây. Với lấy mẫu đều không hoàn lại, support kỳ vọng của một cặp là `N × L(L−1)/(128×127)`, với `N` là số giao dịch và `L` là độ dài. Kỳ vọng tăng từ khoảng 468 ở `L=20` lên 738 ở `L=25`, vượt qua ngưỡng 500. Số cặp phổ biến thực tế vì thế tăng từ 588 lên 8.128. Ở độ dài 25, việc mở rộng từ các cặp khiến thuật toán xét thêm 341.376 bộ ba, dù tất cả đều dưới ngưỡng. Bước nhảy trên đồ thị phản ánh cả chi phí xử lý giao dịch dài hơn lẫn phần tìm kiếm mở ra khi nhiều cặp vượt ngưỡng. Trong thực tế, tác động này phụ thuộc vào phân bố đồng xuất hiện và ngưỡng đặt trước. [Số liệu thời gian và đầu ra](stats/benchmark.csv)

Thiết kế này có hai giới hạn khi diễn giải. Thứ nhất, số item cố định là 128 nên mật độ `L/128` tăng cùng độ dài, từ 3,9% lên 19,5%; Hình 5 đo tác động chung của độ dài và mật độ, không tách riêng độ dài. Thứ hai, item được chọn ngẫu nhiên độc lập nên không có nhóm item đồng xuất hiện, không có tập dài và gần như không có promotion. Dữ liệu vì vậy phản ánh trường hợp bất lợi của negFIN: nhiều ứng viên phải duyệt danh sách N-info dài nhưng không sinh đầu ra. Đây cũng là lý do thời gian ở độ dài 25 (3,07 giây, không có bộ ba phổ biến nào) lớn hơn nhiều so với Chess, vốn có hơn 100.000 tập đầu ra.

![Mining runtime và số frequent itemset theo transaction length](figures/transaction_length.png)

**Hình 5.** Ảnh hưởng của average transaction length đến mining runtime và số frequent itemset. [Bản PDF](figures/transaction_length.pdf)

## Tối ưu bổ sung: bản Compact

Các thực nghiệm trên chỉ ra hai điểm nghẽn của bản `optimized`. Trên dữ liệu thưa, BMC-tree có hàng trăm nghìn nút, mỗi nút là một đối tượng riêng với `BitVector` và `Dict` con. Trên dữ liệu dày, promotion tạo nhiều vector tổ hợp trung gian (`all_subsets`, `fis_n`) trước khi ghi. Nhóm đã cài đặt bản `compact` để xử lý cả hai điểm nghẽn này. [Cấu trúc nút cũ](../src/structures.jl#L14) · [Bước sinh tập cũ](../src/algorithm/negfin.jl#L134)

Bản `compact` dùng một bảng cạnh chung trong lúc dựng BMC-tree, giữ count và bitmap trong các vector liên tục, rồi sinh từng tập từ các item có cùng support. CLI `--compact` ghi từng tập ngay sau khi sinh. [Mã bản Compact](../src/algorithm/negfin_compact.jl)

Bảng 6 đo API thu kết quả vào vector của `optimized` và `compact` trên Apple M1, Julia 1.11.4, một luồng. Mỗi cặp bộ dữ liệu và phiên bản chạy trong tiến trình riêng, làm nóng trước rồi lấy trung vị 5 lượt khai thác. Tổng cấp phát tính theo lượt có thời gian trung vị. Peak RSS là mức cao nhất của cả tiến trình. Các hình chính ở trên sử dụng bản `optimized` khi đối chiếu với SPMF.

**Bảng 6. So sánh optimized → compact.**

| Dữ liệu | minsup | Runtime (ms) | Tổng cấp phát (MiB) | Peak RSS (MiB) |
|---|---:|---:|---:|---:|
| Chess | 65% | 35,2 → 17,8 | 76,5 → 39,0 | 292,9 → 286,1 |
| Mushroom | 15% | 37,5 → 17,8 | 61,4 → 29,7 | 292,8 → 286,9 |
| Retail | 0,5% | 124,2 → 63,0 | 132,2 → 97,8 | 335,5 → 313,7 |
| T10I4D100K | 0,5% | 847,5 → 327,6 | 501,3 → 318,0 | 766,6 → 475,1 |

Ở Chess và Mushroom, tổng cấp phát giảm khoảng một nửa, trong khi peak RSS chỉ giảm khoảng 6–7 MiB. Hai bộ này có nhiều tập đầu ra. Việc bỏ các danh sách tổ hợp trung gian làm giảm lượng bộ nhớ được cấp phát cộng dồn, còn API trong phép đo vẫn giữ vector kết quả hoàn chỉnh. Trên T10I4D100K, bản Compact giảm khoảng 292 MiB peak RSS với cùng 1.073 tập đầu ra. Với hơn 646.000 nút ở ngưỡng này, việc lưu các nút và bitmap liền nhau là một giải thích phù hợp cho mức giảm lớn trên bộ dữ liệu đó. Bảng 6 đo tác động chung của cả hai thay đổi, nên việc so sánh các bản chỉ bật một kỹ thuật sẽ cần thiết để định lượng phần đóng góp riêng.

Bản `compact` khớp từng tập và support với SPMF trên bảy bộ dữ liệu ở ngưỡng kiểm thử của mỗi bộ. Khi chạy CLI trên Chess ở 65%, cả hai bản ghi cùng nội dung cho 111.239 tập. [Bảng kiểm tra với SPMF](spmf_comparison.md)

Để lặp lại một cấu hình, thay tên file dữ liệu và ngưỡng trong hai lệnh sau. Ngưỡng ở đây viết dưới dạng tỷ lệ.

```sh
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl --worker optimization optimized chess 0.65 1.0
julia --startup-file=no --threads=1 --project=. tests/test_benchmark.jl --worker optimization compact chess 0.65 1.0
```

## Điểm mạnh và điểm yếu so với SPMF

**Điểm mạnh.**
- Đúng hoàn toàn: khớp 100% từng tập và support với SPMF ở 20 cấu hình của chương này và 7 bộ dữ liệu của Chương 1.
- Sau warm-up, Julia đọc, khai thác và ghi nhanh hơn SPMF ở cả năm ngưỡng T10I4D100K và bốn ngưỡng Retail (Hình 1).
- Trên Accidents ở ngưỡng 60%, thời gian khai thác tăng gần tuyến tính theo số giao dịch trong dải khảo sát (Hình 4).
- Bản `compact` giảm thêm RAM và thời gian, rõ nhất trên dữ liệu thưa (Bảng 6).

**Điểm yếu.**
- RAM nền khoảng 270 MiB của runtime Julia, lớn hơn phần RAM thực sự dùng cho khai thác trên các bộ nhỏ.
- Sau warm-up, tổng thời gian đọc, khai thác và ghi của Julia cao hơn SPMF ở cả mười cấu hình Chess và Mushroom.
- Nhạy với độ dài danh sách N-info: giao dịch dài và ít tiền tố chung làm thời gian tăng mạnh dù không có đầu ra (độ dài 25).
- Chỉ chạy một luồng.

## Hướng tối ưu tiếp theo

1. **Song song hoá theo nhánh mức 1.** Cây con của mỗi item mức 1 chỉ đọc Nodeset dùng chung, nên các nhánh độc lập với nhau. Có thể giao mỗi nhánh cho một tác vụ `Threads.@spawn` với buffer riêng cho mỗi luồng rồi gộp kết quả. Kích thước các nhánh chênh lệch nhiều, nên cần lập lịch nhánh nặng trước để tránh mất cân bằng. Thực nghiệm phù hợp là T10I4D100K ở 0,3% và dữ liệu tổng hợp độ dài 25, nơi phần duyệt N-info chiếm ưu thế.
2. **Sắp N-info theo count giảm dần.** Tổng count không phụ thuộc thứ tự cộng nên kết quả không đổi, nhưng duyệt các N-info có count lớn trước giúp tổng vượt `support(P) − minsup_count` sớm hơn, tức tỉa sớm kích hoạt sau ít lượt đọc hơn. NegNodeset ở mức sâu là dãy con của danh sách nguồn nên giữ nguyên thứ tự; chỉ cần sắp một lần mỗi Nodeset sau khi dựng. Đo bằng bộ đếm lượt đọc N-info trên Retail và T10I4D100K.

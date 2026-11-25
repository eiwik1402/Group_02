# Chương 3 · Ứng dụng 1 · Phân tích giỏ hàng với UCI Online Retail

## Dữ liệu và cách tạo giao dịch

Ứng dụng tìm các mặt hàng thường được mua chung trong một hóa đơn để đưa ra gợi ý mua kèm. UCI Online Retail ghi lại 541.909 dòng chi tiết hóa đơn từ ngày 01/12/2010 đến 09/12/2011 của một nhà bán lẻ trực tuyến ở Anh chuyên bán quà tặng, với nhiều khách mua sỉ. [Chen, D. (2015), UCI Online Retail, CC BY 4.0](https://doi.org/10.24432/C5BW33)

Chọn `InvoiceNo` làm khóa giỏ hàng và `StockCode` làm định danh mặt hàng. Đếm mỗi mã hàng đúng một lần trong một giỏ, kể cả khi mã đó xuất hiện trên nhiều dòng hoặc khách mua nhiều đơn vị. Giữ hóa đơn theo mã hóa đơn, kể cả khi thiếu mã khách hàng. Mỗi mã hàng được ánh xạ sang một số nguyên theo thứ tự mã tăng dần; khi một mã có nhiều mô tả, tên hiển thị lấy mô tả xuất hiện nhiều nhất, với thứ tự chữ cái để xử lý trường hợp hòa.

Giữ các dòng có số lượng và giá dương. Quy ước mã hàng giữ mã có năm chữ số, hậu tố chữ tùy chọn và hai nhóm ngoại lệ `DCGS…` và `PADS` dựa trên mô tả. Các mã nằm ngoài phạm vi này gồm phí giao hàng, phí sàn, phiếu quà tặng và điều chỉnh hóa đơn. Mỗi dòng bị loại được gán lý do đầu tiên trong thứ tự lọc đã nêu ở bảng.

| Bước | Số dòng |
|---|---:|
| Dữ liệu gốc | 541.909 |
| Loại hóa đơn hủy có tiền tố `C` | 9.288 |
| Loại dòng số lượng không dương còn lại | 1.336 |
| Loại dòng giá không dương còn lại | 1.181 |
| Loại mã nằm ngoài phạm vi hàng hóa đã chọn | 2.343 |
| Dòng còn lại | 527.761 |

Gộp 10.471 dòng lặp theo cặp hóa đơn–mã hàng, thu được **19.773 giỏ và 3.799 sản phẩm**. Giỏ trung bình có 26,16 mã hàng; giỏ lớn nhất có 1.106 mã. Có 17.901 giỏ từ Vương quốc Anh, chiếm 90,5%. [Thống kê và SHA-256 dữ liệu nguồn](market_basket/summary.json)

## Khai thác tập phổ biến và sinh luật

Notebook gọi `negFIN Compact` của nhóm để lấy support tuyệt đối của các tập phổ biến từ tệp giao dịch SPMF. Với mỗi tập phổ biến $S$ có từ hai item, chương trình xét từng tập con không rỗng $X$ thực sự của $S$ và tạo luật $X \to Y$ với $Y = S \setminus X$. Vì $X$ và $Y$ là tập con của tập phổ biến $S$, support của cả hai vế đều có trong kết quả negFIN và đạt ngưỡng `minsup`.

Gọi $N$ là số giỏ và $c(Z)$ là số giỏ chứa tập $Z$. Support của luật bằng $c(X\cup Y)/N$, confidence bằng $c(X\cup Y)/c(X)$, và lift bằng confidence chia cho $c(Y)/N$. Chương trình lọc theo `minconf` và xếp luật theo lift giảm dần. Khi lift bằng nhau, ưu tiên luật có số giỏ chứa cả hai vế cao hơn, rồi theo confidence và thứ tự mã hàng. [Định nghĩa các chỉ số](https://cran.r-project.org/web/packages/arules/vignettes/interest-measures.html)

Cấu hình chính là **minsup 1% và minconf 60%**, tương ứng ít nhất 198 hóa đơn chứa cả hai vế. Hai mức support còn lại cho thấy quy mô kết quả thay đổi thế nào khi giữ nguyên ngưỡng confidence.

| Minsup | Hóa đơn tối thiểu | Tập phổ biến | Luật đạt minconf 60% |
|---|---:|---:|---:|
| 2% | 396 | 395 | 30 |
| **1%** | **198** | **2.026** | **574** |
| 0,5% | 99 | 17.498 | 15.749 |

Hạ minsup từ 1% xuống 0,5% làm số luật tăng khoảng 27 lần. Mức 1% giữ ngưỡng đủ để mỗi tổ hợp được báo cáo xuất hiện trên ít nhất 198 hóa đơn và vẫn có đủ luật để xếp hạng.

## Top 10 luật theo lift

Bảng viết gọn tên theo loại gia vị trong nhóm sản phẩm thẻ đánh dấu cây gia vị (herb marker). Tên gốc, mã sản phẩm và số giỏ chứa từng vế có trong [CSV top 10](market_basket/top10_rules.csv). Chương trình đã đếm lại trực tiếp support của vế trái, vế phải và hợp hai vế cho cả 10 luật.

| Hạng | Vế trái | Vế phải | Số hóa đơn | Support | Confidence | Lift |
|---:|---|---|---:|---:|---:|---:|
| 1 | Rosemary + Parsley | Thyme | 203 | 1,03% | 94,42% | 78,77 |
| 2 | Thyme | Rosemary + Parsley | 203 | 1,03% | 85,65% | 78,77 |
| 3 | Thyme + Parsley | Rosemary | 203 | 1,03% | 95,31% | 78,52 |
| 4 | Rosemary | Thyme + Parsley | 203 | 1,03% | 84,58% | 78,52 |
| 5 | Thyme + Basil | Rosemary | 200 | 1,01% | 95,24% | 78,46 |
| 6 | Rosemary | Thyme + Basil | 200 | 1,01% | 83,33% | 78,46 |
| 7 | Rosemary + Basil | Thyme | 200 | 1,01% | 93,46% | 77,97 |
| 8 | Thyme | Rosemary + Basil | 200 | 1,01% | 84,39% | 77,97 |
| 9 | Thyme | Rosemary | 221 | 1,12% | 93,25% | 76,83 |
| 10 | Rosemary | Thyme | 221 | 1,12% | 92,08% | 76,83 |

## Ý nghĩa kinh doanh

- **Gợi ý mua kèm.** Trong 215 giỏ có thẻ Rosemary và Parsley, 203 giỏ cũng có thẻ Thyme, tương đương 94,42%. Xác suất mua Thyme trên toàn bộ giỏ là khoảng 1,20%, nên đây là một gợi ý cụ thể khi khách đã chọn hai thẻ còn lại. Với chiều đảo, 85,65% giỏ có Thyme cũng chứa bộ Rosemary và Parsley. Hai chiều có cùng lift nhưng confidence khác nhau.
- **Thử nghiệm combo.** Rosemary và Thyme cùng xuất hiện trên 221 hóa đơn và có mặt trong cả ba tập hàng phân biệt tạo nên top 10 luật. Có thể dùng cặp này làm điểm bắt đầu cho combo thẻ cây gia vị, rồi thử thêm Parsley hoặc Basil. Đo tỷ lệ thêm sản phẩm và giá trị đơn hàng bằng thử nghiệm đối chứng trước khi quyết định áp dụng rộng.
- **Phạm vi diễn giải.** Cả 10 luật thuộc một dòng sản phẩm. Các chiều đảo và tập chồng lấp mô tả cùng một cụm mua chung, vì vậy nên gom chúng lại khi đề xuất hành động. Dù lift cao, các luật đầu bảng chỉ bao phủ khoảng 1% hóa đơn. Dữ liệu chủ yếu từ Anh, có nhiều đơn mua sỉ và giỏ rất lớn, nên kết quả mô tả hành vi của nhà bán lẻ trong kỳ quan sát. Hiệu quả của việc hiển thị gợi ý mua kèm cần được đo riêng.

[Notebook tái chạy](../notebooks/ung_dung_1.ipynb) · [Mã chuẩn bị dữ liệu và sinh luật](../scripts/market_basket.py)

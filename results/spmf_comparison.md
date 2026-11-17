# So khớp negFIN (Julia) với SPMF

Khớp = itemset có trong cả hai với cùng support.
Precision = khớp / số itemset của ta; Recall = khớp / số itemset của SPMF.

| CSDL | minsup | SPMF | negFIN (Julia) | Khớp | Precision | Recall |
|---|---|---|---|---|---|---|
| chess | 0.7 | 48731 | 48731 | 48731 | 100.00% | 100.00% |
| mushrooms | 0.2 | 53337 | 53337 | 53337 | 100.00% | 100.00% |
| connect | 0.9 | 27127 | 27127 | 27127 | 100.00% | 100.00% |
| pumsb | 0.85 | 20527 | 20527 | 20527 | 100.00% | 100.00% |
| retail | 0.005 | 580 | 580 | 580 | 100.00% | 100.00% |
| T10I4D100K | 0.005 | 1073 | 1073 | 1073 | 100.00% | 100.00% |
| accidents | 0.6 | 2074 | 2074 | 2074 | 100.00% | 100.00% |

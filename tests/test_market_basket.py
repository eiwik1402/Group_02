import math
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from openpyxl import Workbook

from scripts.market_basket import (
    association_rules, download_archive, mine_itemsets, normalize_identifier,
    normalize_number, prepare_baskets, verify_rules,
)


class MarketBasketTests(unittest.TestCase):
    def test_invoice_cleanup_deduplication_and_labels(self):
        rows = [
            ("100001", "85123a", "Heart", "2", "3.0", "United Kingdom "),
            ("100001", "85123A", "Heart", 1, 3.0, "France"),
            ("100001", "22386.0", "Jumbo bag", 1, 2.0, "France"),
            ("100002", "85123A", "Heart holder", 1, 3.0, "France"),
            ("100002", "DCGSSBOY", "Party bag", 1, 2.0, "France"),
            ("100002", "PADS", "Cushion pads", 1, 2.0, "France"),
            ("C100003", "85123A", "Heart", 1, 3.0, "France"),
            ("100004", "22386", "Jumbo bag", -1, 2.0, "France"),
            ("100005", "22386", "Jumbo bag", 1, 0.0, "France"),
            ("100006", "POST", "Postage", 1, 2.0, "France"),
            (None, "22386", "Jumbo bag", 1, 2.0, "France"),
        ]
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "retail.xlsx"
            workbook = Workbook()
            workbook.active.append(("InvoiceNo", "StockCode", "Description", "Quantity", "UnitPrice", "Country"))
            for row in rows:
                workbook.active.append(row)
            workbook.save(source)
            workbook.close()
            baskets, ids, labels, summary = prepare_baskets(source)

        self.assertEqual(baskets, [frozenset({1, 2}), frozenset({2, 3, 4})])
        self.assertEqual(ids, {"22386": 1, "85123A": 2, "DCGSSBOY": 3, "PADS": 4})
        self.assertEqual(labels[2], "Heart")
        self.assertEqual(summary["duplicate_product_presences_collapsed"], 1)
        self.assertEqual(summary["uk_baskets"], 1)
        self.assertEqual(summary["removed_rows"], {
            "missing_fields": 1, "cancelled_invoice": 1, "nonpositive_quantity": 1,
            "nonpositive_price": 1, "excluded_stock_code": 1,
        })

    def test_normalizes_numeric_product_identifier(self):
        self.assertEqual(normalize_identifier(85124.0), "85124")
        self.assertEqual(normalize_identifier(" 00124.0 "), "00124")
        self.assertEqual(normalize_identifier(float("nan")), "")
        self.assertEqual(normalize_identifier(True), "")
        self.assertIsNone(normalize_number(True))
        self.assertIsNone(normalize_number("nan"))

    def test_replaces_corrupt_download_cache(self):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            cached = work / "online-retail.zip"
            cached.write_bytes(b"bad cache")
            valid = work / "download.zip"
            with ZipFile(valid, "w") as archive:
                archive.writestr("Online Retail.xlsx", b"file")
            with valid.open("rb") as response:
                with patch("scripts.market_basket.urlopen", return_value=response) as download:
                    self.assertEqual(download_archive(work), cached)
                    download.assert_called_once()
            self.assertEqual(cached.read_bytes(), valid.read_bytes())
            with patch("scripts.market_basket.urlopen") as download:
                self.assertEqual(download_archive(work), cached)
                download.assert_not_called()

    def test_itemset_parser_skips_comments_and_orders_items(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "itemsets.txt"
            output.write_text("  \n# note\n@source\n% note\n2 1 #SUP: 3\n", encoding="utf-8")
            with patch("scripts.market_basket.subprocess.run"):
                self.assertEqual(mine_itemsets("julia", "input.txt", output, 0.5), {(1, 2): 3})

    def test_rules_rank_include_threshold_and_recount(self):
        counts = {(1,): 4, (2,): 3, (3,): 3, (1, 2): 3, (1, 3): 2, (2, 3): 2, (1, 2, 3): 2}
        baskets = list(map(frozenset, [(1, 2, 3), (1, 2, 3), (1, 2), (1,), (3,)]))
        ranked = association_rules(counts, 5, 0.75)
        self.assertEqual([(r.lhs, r.rhs) for r in ranked],
                         [((1, 3), (2,)), ((2,), (1,)), ((1,), (2,)), ((2, 3), (1,))])
        self.assertAlmostEqual(ranked[0].lift, 5 / 3)
        self.assertEqual(ranked[2].confidence, 0.75)
        self.assertEqual(len(association_rules(counts, 5, math.nextafter(0.75, 1.0))), 3)
        verify_rules(ranked, baskets)
        with self.assertRaises(ValueError):
            verify_rules(ranked, baskets[1:])


if __name__ == "__main__":
    unittest.main()

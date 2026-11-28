"""Run Chapter 3 Market Basket Analysis on UCI Online Retail."""
import argparse
import csv
import hashlib
import json
import re
import shutil
import subprocess
from collections import Counter, defaultdict
from dataclasses import dataclass
from io import BytesIO
from itertools import combinations
from math import isfinite
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.error import URLError
from urllib.request import urlopen
from zipfile import BadZipFile, ZipFile
import zlib

from openpyxl import load_workbook


ROOT = Path(__file__).resolve().parents[1]
SOURCE_URL = "https://archive.ics.uci.edu/static/public/352/online%2Bretail.zip"
PRODUCT_CODE = re.compile(r"(?:[0-9]{5}[A-Z]*|DCGS[A-Z0-9]+|PADS)")
INPUT_COLUMNS = ("InvoiceNo", "StockCode", "Description", "Quantity", "UnitPrice", "Country")


def has_online_retail(path):
    if not path.is_file():
        return False
    try:
        with ZipFile(path) as archive:
            return "Online Retail.xlsx" in archive.namelist() and archive.testzip() is None
    except (BadZipFile, OSError, EOFError, zlib.error):
        return False


def download_archive(work_dir):
    source = work_dir / "online-retail.zip"
    if not has_online_retail(source):
        with TemporaryDirectory(dir=work_dir) as directory:
            temporary = Path(directory) / source.name
            try:
                with urlopen(SOURCE_URL, timeout=120) as response, temporary.open("wb") as target:
                    shutil.copyfileobj(response, target)
            except URLError:
                curl = shutil.which("curl")
                if curl is None:
                    raise
                subprocess.run(
                    [curl, "-fsSL", "--retry", "2", "--connect-timeout", "15",
                     "--max-time", "240", "-o", str(temporary), SOURCE_URL],
                    check=True,
                )
            if not has_online_retail(temporary):
                raise ValueError("The UCI ZIP is corrupt or missing Online Retail.xlsx")
            temporary.replace(source)
    return source


def read_workbook(source):
    if source.suffix.lower() == ".zip":
        with ZipFile(source) as archive:
            source = BytesIO(archive.read("Online Retail.xlsx"))
    return load_workbook(source, read_only=True, data_only=True)


def normalize_identifier(value):
    if value is None or isinstance(value, bool):
        return ""
    if isinstance(value, float):
        if not isfinite(value):
            return ""
        if value.is_integer():
            value = int(value)
    cleaned = str(value).strip().upper()
    if re.fullmatch(r"[0-9]+\.0+", cleaned):
        return cleaned.split(".", 1)[0]
    return cleaned


def normalize_number(value):
    if isinstance(value, bool):
        return None
    try:
        number = float(value)
    except (TypeError, ValueError, OverflowError):
        return None
    return number if isfinite(number) else None


def prepare_baskets(source):
    invoice_products = defaultdict(set)
    descriptions = defaultdict(Counter)
    removed_rows = Counter()
    excluded_codes = Counter()
    uk_invoices = set()
    raw_rows = 0

    workbook = read_workbook(source)
    try:
        rows = workbook.active.values
        header = next(rows)
        columns = [header.index(column) for column in INPUT_COLUMNS]
        for row in rows:
            raw_rows += 1
            invoice, code, description, quantity, price, country = (row[i] for i in columns)
            invoice = normalize_identifier(invoice)
            code = normalize_identifier(code)
            quantity = normalize_number(quantity)
            price = normalize_number(price)
            if not invoice or not code or quantity is None or price is None:
                removed_rows["missing_fields"] += 1
            elif invoice.startswith("C"):
                removed_rows["cancelled_invoice"] += 1
            elif quantity <= 0:
                removed_rows["nonpositive_quantity"] += 1
            elif price <= 0:
                removed_rows["nonpositive_price"] += 1
            elif not PRODUCT_CODE.fullmatch(code):
                removed_rows["excluded_stock_code"] += 1
                excluded_codes[code] += 1
            else:
                invoice_products[invoice].add(code)
                if str(country).strip() == "United Kingdom":
                    uk_invoices.add(invoice)
                if description and (label := str(description).strip()):
                    descriptions[code][label] += 1
    finally:
        workbook.close()

    if not invoice_products:
        raise ValueError("No valid invoices remain after filtering")

    codes = sorted({code for products in invoice_products.values() for code in products})
    ids = {code: index for index, code in enumerate(codes, start=1)}
    labels = {}
    for code in codes:
        frequencies = descriptions[code]
        labels[ids[code]] = min(frequencies, key=lambda name: (-frequencies[name], name)) if frequencies else code
    baskets = [frozenset(ids[code] for code in invoice_products[invoice])
               for invoice in sorted(invoice_products)]

    retained_rows = raw_rows - sum(removed_rows.values())
    presences = sum(map(len, baskets))
    summary = {
        "raw_rows": raw_rows,
        "removed_rows": dict(sorted(removed_rows.items())),
        "excluded_stock_codes": dict(sorted(excluded_codes.items())),
        "retained_rows": retained_rows,
        "duplicate_product_presences_collapsed": retained_rows - presences,
        "baskets": len(baskets),
        "uk_baskets": len(uk_invoices),
        "products": len(codes),
        "mean_basket_size": presences / len(baskets),
        "max_basket_size": max(map(len, baskets)),
    }
    return baskets, ids, labels, summary


def write_baskets(work_dir, baskets, ids, labels):
    path = work_dir / "transactions.txt"
    with path.open("w", encoding="utf-8") as output:
        for basket in baskets:
            print(*sorted(basket), file=output)
    with (work_dir / "products.csv").open("w", encoding="utf-8", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(("item_id", "stock_code", "description"))
        writer.writerows((item, code, labels[item]) for code, item in ids.items())
    return path


def mine_itemsets(julia, transactions, output, minsup):
    command = [julia, "--startup-file=no", "--project=.", "main.jl", "--compact",
               str(transactions), str(output), str(minsup)]
    subprocess.run(command, cwd=ROOT, check=True)
    with output.open(encoding="utf-8") as itemsets:
        counts = {}
        for line in itemsets:
            line = line.strip()
            if not line or line[0] in "#%@":
                continue
            items, count = line.split("#SUP:")
            counts[tuple(sorted(map(int, items.split())))] = int(count)
    return counts


@dataclass(frozen=True)
class Rule:
    lhs: tuple
    rhs: tuple
    count: int
    lhs_count: int
    rhs_count: int
    support: float
    confidence: float
    lift: float


def association_rules(counts, basket_count, minconf):
    rules = []
    for union, count in counts.items():
        for size in range(1, len(union)):
            for lhs in combinations(union, size):
                rhs = tuple(item for item in union if item not in lhs)
                lhs_count = counts[lhs]
                confidence = count / lhs_count
                if confidence >= minconf:
                    rhs_count = counts[rhs]
                    rules.append(Rule(lhs, rhs, count, lhs_count, rhs_count, count / basket_count,
                                      confidence, (count * basket_count) / (lhs_count * rhs_count)))
    rules.sort(key=lambda rule: (-rule.lift, -rule.count, -rule.confidence, rule.lhs, rule.rhs))
    return rules


def verify_rules(rules, baskets):
    """Recount the three supports for each reported rule directly from the baskets."""
    for rule in rules:
        lhs = frozenset(rule.lhs)
        rhs = frozenset(rule.rhs)
        expected = (rule.lhs_count, rule.rhs_count, rule.count)
        actual = tuple(sum(items <= basket for basket in baskets) for items in (lhs, rhs, lhs | rhs))
        if actual != expected:
            raise ValueError(f"Support mismatch for {rule.lhs} → {rule.rhs}: {actual} != {expected}")


def write_rules(path, rules, ids, labels):
    codes = {item: code for code, item in ids.items()}
    with path.open("w", encoding="utf-8", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(("rank", "lhs_codes", "rhs_codes", "lhs_products", "rhs_products",
                         "lhs_count", "rhs_count", "support_count", "support", "confidence", "lift"))
        for rank, rule in enumerate(rules, start=1):
            writer.writerow((rank, " | ".join(codes[i] for i in rule.lhs),
                             " | ".join(codes[i] for i in rule.rhs),
                             " | ".join(labels[i] for i in rule.lhs),
                             " | ".join(labels[i] for i in rule.rhs),
                             rule.lhs_count, rule.rhs_count, rule.count,
                             f"{rule.support:.8f}", f"{rule.confidence:.8f}", f"{rule.lift:.8f}"))


def run_analysis(work_dir, *, source=None, julia="julia", minsup=0.01, minconf=0.60,
                 comparison_minsups=()):
    thresholds = sorted({minsup, *comparison_minsups}, reverse=True)
    if not all(0 < value <= 1 for value in thresholds) or not 0 <= minconf <= 1:
        raise ValueError("minsup must be in (0, 1] and minconf in [0, 1]")

    work_dir = Path(work_dir).resolve()
    work_dir.mkdir(parents=True, exist_ok=True)
    source = download_archive(work_dir) if source is None else Path(source).resolve()
    julia = shutil.which(julia)
    if julia is None:
        raise FileNotFoundError("Install Julia and put the julia command on PATH")
    julia = str(Path(julia).absolute())

    baskets, ids, labels, summary = prepare_baskets(source)
    transactions = write_baskets(work_dir, baskets, ids, labels)
    experiments = []
    for threshold in thresholds:
        output = work_dir / f"itemsets-{threshold}.txt"
        counts = mine_itemsets(julia, transactions, output, threshold)
        rules = association_rules(counts, len(baskets), minconf)
        experiments.append({
            "minsup": threshold,
            "frequent_itemsets": len(counts),
            "max_itemset_size": max(map(len, counts), default=0),
            "qualifying_rules": len(rules),
        })
        if threshold == minsup:
            top_rules = rules[:10]

    verify_rules(top_rules, baskets)
    write_rules(work_dir / "top10_rules.csv", top_rules, ids, labels)
    source_hash = hashlib.sha256(source.read_bytes()).hexdigest()
    summary.update(source=source.name, source_sha256=source_hash, minsup=minsup, minconf=minconf,
                   experiments=experiments, verified_top_rules=len(top_rules))
    (work_dir / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n",
                                           encoding="utf-8")
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work-dir", type=Path, default=ROOT / "results" / "market_basket_run")
    parser.add_argument("--input", type=Path, help="Downloaded UCI ZIP or XLSX file")
    parser.add_argument("--julia", default="julia")
    parser.add_argument("--minsup", type=float, default=0.01)
    parser.add_argument("--minconf", type=float, default=0.60)
    parser.add_argument("--comparison-minsup", type=float, action="append", default=[],
                        help="Extra support threshold. Can be passed several times.")
    args = parser.parse_args()
    summary = run_analysis(args.work_dir, source=args.input, julia=args.julia,
                           minsup=args.minsup, minconf=args.minconf,
                           comparison_minsups=args.comparison_minsup)
    for field in ("baskets", "products", "verified_top_rules"):
        print(f"{field} = {summary[field]}")
    print(f"Results: {args.work_dir.resolve()}")


if __name__ == "__main__":
    main()

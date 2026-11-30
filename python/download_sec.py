"""Download the SEC Financial Statement Data Sets and keep only our 6 companies.

For every quarter between --start and --end:
  1. downloads https://www.sec.gov/files/dera/data/financial-statement-data-sets/<q>.zip
  2. extracts sub.txt, num.txt, tag.txt and pre.txt
  3. keeps only the filings of the CIKs in data/ref/ref_company.csv
  4. writes data/processed/<table>/<q>.parquet (all columns as text; types are set in SQL)
  5. deletes the zip and the .txt files (use --keep-raw to keep them)

The SEC asks automated downloads to identify themselves with a name and an email
in the User-Agent. Set it once in PowerShell before running:
    $env:SEC_USER_AGENT = "Javier Rubio Echevarria tu_correo@ejemplo.com"

Usage:
    python python/download_sec.py                 # 2015q1 to the latest published quarter
    python python/download_sec.py --start 2026q1  # only some quarters
"""

import argparse
import csv
import datetime as dt
import os
import shutil
import sys
import time
import zipfile
from pathlib import Path

import duckdb
import requests

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
PROCESSED = ROOT / "data" / "processed"
REF_COMPANY = ROOT / "data" / "ref" / "ref_company.csv"
BASE_URL = "https://www.sec.gov/files/dera/data/financial-statement-data-sets/{q}.zip"
TABLES = ["sub", "num", "tag", "pre"]


def quarters(start: str, end: str):
    y, q = int(start[:4]), int(start[-1])
    ey, eq = int(end[:4]), int(end[-1])
    while (y, q) <= (ey, eq):
        yield f"{y}q{q}"
        q += 1
        if q == 5:
            y, q = y + 1, 1


def current_quarter() -> str:
    today = dt.date.today()
    return f"{today.year}q{(today.month - 1) // 3 + 1}"


def load_ciks() -> list[int]:
    with open(REF_COMPANY, newline="", encoding="utf-8") as f:
        return [int(row["cik"]) for row in csv.DictReader(f)]


def download(q: str, user_agent: str) -> Path | None:
    target = RAW / f"{q}.zip"
    if target.exists():
        return target
    url = BASE_URL.format(q=q)
    r = requests.get(url, headers={"User-Agent": user_agent}, stream=True, timeout=120)
    if r.status_code == 404:
        return None
    r.raise_for_status()
    tmp = target.with_suffix(".part")
    with open(tmp, "wb") as f:
        for chunk in r.iter_content(chunk_size=1 << 20):
            f.write(chunk)
    tmp.rename(target)
    return target


def read_txt(con, path: Path, lenient: bool = False) -> str:
    """SQL fragment that reads one SEC tab-delimited file as text columns.

    Some fields (e.g. num.segments) are wrapped in double quotes and contain tabs,
    so quoting must stay on. lenient=True is a fallback for rows that still break
    the parser; those rows are skipped and reported.
    """
    p = path.as_posix()
    extra = ", strict_mode=false, ignore_errors=true" if lenient else ""
    return (f"read_csv('{p}', delim='\\t', header=true, quote='\"', escape='\"', "
            f"all_varchar=true{extra})")


def create_filtered(con, name: str, select_sql: str, path: Path) -> None:
    """Run a CREATE ... AS SELECT reading `path`; retry in lenient mode if parsing fails."""
    try:
        con.execute(f"CREATE OR REPLACE TEMP TABLE {name} AS " + select_sql.format(src=read_txt(con, path)))
    except duckdb.Error as e:
        print(f"    {path.name}: strict read failed ({str(e).splitlines()[0][:90]}...), retrying lenient")
        con.execute(f"CREATE OR REPLACE TEMP TABLE {name} AS " + select_sql.format(src=read_txt(con, path, True)))


def process(con, q: str, zip_path: Path, ciks: list[int], keep_raw: bool) -> None:
    folder = RAW / q
    folder.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path) as z:
        for t in TABLES:
            z.extract(f"{t}.txt", folder)

    for t in TABLES:
        (PROCESSED / t).mkdir(parents=True, exist_ok=True)

    cik_list = ", ".join(str(c) for c in ciks)
    create_filtered(con, "k_sub",
        f"SELECT * FROM {{src}} WHERE TRY_CAST(cik AS BIGINT) IN ({cik_list})",
        folder / "sub.txt")
    create_filtered(con, "k_num",
        "SELECT n.* FROM {src} n SEMI JOIN k_sub s ON n.adsh = s.adsh",
        folder / "num.txt")
    create_filtered(con, "k_pre",
        "SELECT p.* FROM {src} p SEMI JOIN k_sub s ON p.adsh = s.adsh",
        folder / "pre.txt")
    create_filtered(con, "k_tag",
        "SELECT t.* FROM {src} t WHERE (t.tag, t.version) IN "
        "(SELECT tag, version FROM k_num UNION SELECT tag, version FROM k_pre)",
        folder / "tag.txt")
    for t in TABLES:
        out = (PROCESSED / t / f"{q}.parquet").as_posix()
        con.execute(f"COPY k_{t} TO '{out}' (FORMAT parquet)")

    counts = {t: con.execute(f"SELECT COUNT(*) FROM k_{t}").fetchone()[0] for t in TABLES}
    print(f"  {q}: " + ", ".join(f"{t}={n:,}" for t, n in counts.items()))

    if not keep_raw:
        shutil.rmtree(folder, ignore_errors=True)
        zip_path.unlink(missing_ok=True)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--start", default="2015q1")
    parser.add_argument("--end", default=current_quarter())
    parser.add_argument("--keep-raw", action="store_true")
    args = parser.parse_args()

    user_agent = os.environ.get("SEC_USER_AGENT", "").strip()
    if "@" not in user_agent:
        sys.exit('Set SEC_USER_AGENT first, e.g. $env:SEC_USER_AGENT = "Nombre Apellido correo@ejemplo.com"')

    RAW.mkdir(parents=True, exist_ok=True)
    ciks = load_ciks()
    con = duckdb.connect()
    missing = []

    for q in quarters(args.start, args.end):
        if (PROCESSED / "sub" / f"{q}.parquet").exists():
            print(f"  {q}: already processed, skipped")
            continue
        zip_path = download(q, user_agent)
        if zip_path is None:
            missing.append(q)
            print(f"  {q}: not published yet")
            continue
        try:
            process(con, q, zip_path, ciks, args.keep_raw)
        except Exception as e:  # keep going, report at the end
            missing.append(q)
            print(f"  {q}: ERROR {e}")
        time.sleep(1)  # be polite with sec.gov

    if missing:
        print("\nQuarters not available or with errors:", ", ".join(missing))
    print("Done.")


if __name__ == "__main__":
    main()

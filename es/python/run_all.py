"""Run every SQL file of the project in order against ai_capex.duckdb.

Order: sql/00_setup/*.sql, then sql/01_*.sql ... sql/14_*.sql, then the checks.
Files that only contain comments are skipped, so you can run this at any stage.
Every file in sql/99_checks/ must return 0 rows; otherwise it is reported as FAILED.

Usage:
    python python/run_all.py
"""

import os
import re
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "ai_capex.duckdb"
SQL = ROOT / "sql"


def has_sql(text: str) -> bool:
    no_block = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    lines = [l for l in no_block.splitlines() if l.strip() and not l.strip().startswith("--")]
    return bool(lines)


def main() -> None:
    os.chdir(ROOT)  # relative paths in the SQL files start at the project root
    con = duckdb.connect(str(DB))

    steps = sorted((SQL / "00_setup").glob("*.sql")) + sorted(SQL.glob("[0-9][0-9]_*.sql"))
    for f in steps:
        text = f.read_text(encoding="utf-8")
        if not has_sql(text):
            print(f"skip  {f.relative_to(ROOT)} (empty)")
            continue
        try:
            con.execute(text)
            print(f"ok    {f.relative_to(ROOT)}")
        except Exception as e:
            print(f"ERROR {f.relative_to(ROOT)}\n      {e}")
            sys.exit(1)

    failed = 0
    for f in sorted((SQL / "99_checks").glob("*.sql")):
        text = f.read_text(encoding="utf-8")
        if not has_sql(text):
            continue
        rows = con.execute(text).fetchall()
        status = "PASS " if not rows else "FAIL "
        failed += bool(rows)
        print(f"{status} {f.relative_to(ROOT)} ({len(rows)} rows)")

    # Export every analysis table (mart_*) to outputs/tables/ so results can be read without DuckDB
    out = ROOT / "outputs" / "tables"
    out.mkdir(parents=True, exist_ok=True)
    marts = [r[0] for r in con.execute(
        "SELECT table_name FROM information_schema.tables WHERE table_name LIKE 'mart_%' ORDER BY 1"
    ).fetchall()]
    for t in marts:
        con.execute(f"COPY {t} TO '{(out / (t + '.csv')).as_posix()}' (HEADER, DELIMITER ',')")
    print(f"exported {len(marts)} tables to outputs/tables/")

    con.close()
    if failed:
        sys.exit(f"{failed} check(s) failed")


if __name__ == "__main__":
    main()

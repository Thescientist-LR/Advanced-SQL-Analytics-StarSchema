#!/usr/bin/env python3
"""
Build the star schema in an in-memory SQLite database, load the CSV seed data,
then run every query in queries.sql and print each result as a table.

    python run_queries.py

No database server, no dependencies beyond the Python standard library.
"""

import csv
import pathlib
import re
import sqlite3

HERE = pathlib.Path(__file__).parent


def build(conn):
    conn.executescript((HERE / "schema.sql").read_text())

    with open(HERE / "dim_customers.csv", newline="") as fh:
        rows = list(csv.DictReader(fh))
    conn.executemany(
        "INSERT INTO dim_customers (customer_id, customer_name, segment, region, signup_date)"
        " VALUES (:customer_id, :customer_name, :segment, :region, :signup_date)",
        rows,
    )

    with open(HERE / "fact_orders.csv", newline="") as fh:
        rows = list(csv.DictReader(fh))
    conn.executemany(
        "INSERT INTO fact_orders (order_id, customer_id, order_date, order_total)"
        " VALUES (:order_id, :customer_id, :order_date, :order_total)",
        rows,
    )
    conn.commit()


def split_queries(sql_text):
    """Split on the '-- @query N | title' markers."""
    parts = re.split(r"--\s*@query\s+(\d+)\s*\|\s*(.+)", sql_text)
    out = []
    for i in range(1, len(parts), 3):
        out.append((parts[i].strip(), parts[i + 1].strip(), parts[i + 2].strip()))
    return out


def show(cursor):
    headers = [d[0] for d in cursor.description]
    rows = cursor.fetchall()
    if not rows:
        print("  (no rows)")
        return
    widths = [len(h) for h in headers]
    for row in rows:
        for i, v in enumerate(row):
            widths[i] = max(widths[i], len(f"{v:,}" if isinstance(v, (int, float)) else str(v)))
    line = "  ".join(h.ljust(widths[i]) for i, h in enumerate(headers))
    print(line)
    print("  ".join("-" * w for w in widths))
    for row in rows:
        print("  ".join(
            (f"{v:,}".ljust(widths[i]) if isinstance(v, (int, float)) else str(v).ljust(widths[i]))
            for i, v in enumerate(row)))
    print(f"\n  {len(rows)} row(s)")


def main():
    conn = sqlite3.connect(":memory:")
    build(conn)

    total = conn.execute("SELECT COUNT(*), SUM(order_total) FROM fact_orders").fetchone()
    print(f"Loaded {total[0]} orders worth {total[1]:,.2f}\n")

    for number, title, statement in split_queries((HERE / "queries.sql").read_text()):
        print("=" * 78)
        print(f"QUERY {number} — {title}")
        print("=" * 78)
        try:
            show(conn.execute(statement))
        except sqlite3.Error as exc:
            print(f"  SQL error: {exc}")
        print()


if __name__ == "__main__":
    main()

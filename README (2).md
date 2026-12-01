# Advanced SQL Analytics — star schema, CTEs and window functions

A small warehouse you can run in one command: a normalised star schema (`dim_customers` + `fact_orders`), seed data, and five analytical queries that answer questions a business actually asks — ranking, month-over-month growth, running totals, per-region VIP lists and spending quartiles.

## Run it

```bash
python run_queries.py
```

No database server, no installs — it builds an in-memory SQLite database from `schema.sql`, loads the two CSVs, and prints every query's result. First line of output:

```
Loaded 160 orders worth 433,616.80
```

## The schema

```
dim_customers                          fact_orders
├── customer_id   INTEGER PK           ├── order_id    INTEGER PK
├── customer_name TEXT                 ├── customer_id INTEGER FK → dim_customers
├── segment       TEXT (checked)       ├── order_date  TEXT (ISO date)
├── region        TEXT (checked)       └── order_total NUMERIC(12,2) (>= 0)
└── signup_date   TEXT (ISO date)
                                       indexes: (customer_id), (order_date)
```

Three design decisions worth defending:

1. **Attributes live in the dimension, not the fact.** `segment` and `region` are stored once per customer. Putting them on every order row would mean updating thousands of rows when a customer changes region — and getting it wrong eventually.
2. **The month key is `substr(order_date, 1, 7)`, not `DATE_TRUNC`.** `DATE_TRUNC` is PostgreSQL-only; `substr` works identically in SQLite and PostgreSQL, so the same query file runs on both. The PostgreSQL equivalents are written at the bottom of `schema.sql`.
3. **`CHECK` constraints on `segment` and `region`.** A typo like `'North '` with a trailing space silently splits a region in two and quietly corrupts every group-by downstream. The constraint refuses it at insert time.

## The five queries

### 1 · Customer spending rank within segment
`CTE` + `DENSE_RANK()`

```
Enterprise  Adeola Stores      103,817.75   1
Enterprise  Bello & Sons        94,771.90   2
Enterprise  Chika Foods         62,805.26   3
Enterprise  Delta Logistics     60,291.24   4
```

`DENSE_RANK` rather than `RANK`: when two customers tie, `RANK` skips the next position (1, 1, 3) and `DENSE_RANK` does not (1, 1, 2). For "who are our top spenders" the second is the honest answer.

### 2 · Month-over-month revenue growth
`CTE` + `LAG()`

```
month    revenue    previous_month  change      pct_change
2024-01  17,537.27  None            None        None
2024-02  12,131.48  17,537.27       -5,405.79   -30.8
2024-03  17,156.58  12,131.48        5,025.10    41.4
2024-04  13,442.88  17,156.58       -3,713.70   -21.6
```

The first month is `NULL` on purpose — there is no previous month to compare against, and filling in a zero would invent a 100% collapse. `LAG` looks backwards one row in the ordered window; the `ORDER BY` inside the `OVER()` clause is what makes "previous" mean previous.

### 3 · Running cumulative revenue by region
`SUM() OVER (PARTITION BY ... ORDER BY ... ROWS BETWEEN ...)`

```
North  2024-01   6,429.09    6,429.09
North  2024-02   1,284.92    7,714.01
North  2024-03   6,611.72   14,325.73
North  2024-04   4,816.96   19,142.69
```

The explicit frame (`ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`) is written out rather than relied on as a default: the default frame for an ordered window is `RANGE`, which behaves differently when dates or values tie.

### 4 · Top 3 customers per region
Multiple `CTEs` + `ROW_NUMBER()`

```
East   1  Chika Foods         62,805.26
East   2  Garba Electronics   22,177.86
East   3  Kemi Salon           3,251.63
North  1  Adeola Stores      103,817.75
```

`ROW_NUMBER`, not `RANK`: the question is "three per region", so ties must not produce a fourth row. `RANK` is correct when the question is "everyone who is at least third place".

### 5 · Customer revenue quartiles
`NTILE(4)`

```
Adeola Stores      103,817.75   1
Bello & Sons        94,771.90   1
Chika Foods         62,805.26   1
Delta Logistics     60,291.24   2
…
Lanre Studio         3,085.82   4
```

A crude CLV band: with 12 customers each quartile holds exactly 3, but `NTILE` gives the remainder to the *earlier* buckets when the count does not divide evenly — 13 customers would give 4, 3, 3, 3. Worth knowing before someone asks why "top quartile" has one extra account.

## The data

`dim_customers.csv` (12 customers) and `fact_orders.csv` (160 orders, Jan 2024 – Dec 2025) are **synthetic seed data, generated for this repo** — no real company's numbers, no personal data. They are shaped to make the queries interesting rather than flat: three segments, four regions, a seasonal December/January lift, and a deliberate contraction in March 2025.

## What this repo does and does not show

**Shows:** schema design with keys and constraints, CTEs, four different window functions, explicit window frames, and the judgement calls behind each (`DENSE_RANK` vs `RANK` vs `ROW_NUMBER`, `NULL` first month, portable month keys).

**Does not show:** a `dim_date` table (a real warehouse would have one, and then every date query becomes a join), query plans or `EXPLAIN` tuning, or handling of slowly-changing dimensions — a customer who moves region is silently attributed to the new region for their whole history in this design.

## Next I would add

1. A `dim_date` with month, quarter, fiscal period and holiday flags, so date logic stops being string surgery.
2. `EXPLAIN QUERY PLAN` before and after each index, to show the indexes are actually earning their keep.
3. A PostgreSQL run of the same file with `DATE_TRUNC` and `to_char`, and a note on what changes.

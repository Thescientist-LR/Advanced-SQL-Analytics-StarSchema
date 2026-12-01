-- ============================================================
--  Advanced SQL Analytics — star schema
--  Engine: SQLite 3.25+ (window functions). The DDL is also
--  valid in PostgreSQL — see the note at the bottom.
-- ============================================================

DROP TABLE IF EXISTS fact_orders;
DROP TABLE IF EXISTS dim_customers;

-- ------------------------------------------------------------
-- Dimension: one row per customer, attributes only
-- ------------------------------------------------------------
CREATE TABLE dim_customers (
    customer_id    INTEGER PRIMARY KEY,
    customer_name  TEXT NOT NULL,
    segment        TEXT NOT NULL CHECK (segment IN ('Enterprise', 'SMB', 'Consumer')),
    region         TEXT NOT NULL CHECK (region IN ('North', 'South', 'East', 'West')),
    signup_date    TEXT NOT NULL           -- ISO 'YYYY-MM-DD'
);

-- ------------------------------------------------------------
-- Fact: one row per order, foreign key back to the dimension
-- ------------------------------------------------------------
CREATE TABLE fact_orders (
    order_id     INTEGER PRIMARY KEY,
    customer_id  INTEGER NOT NULL REFERENCES dim_customers(customer_id),
    order_date   TEXT NOT NULL,            -- ISO 'YYYY-MM-DD'
    order_total  NUMERIC(12,2) NOT NULL CHECK (order_total >= 0)
);

-- Indexes that the analytical queries actually use
CREATE INDEX idx_fact_orders_customer ON fact_orders(customer_id);
CREATE INDEX idx_fact_orders_date     ON fact_orders(order_date);

-- ------------------------------------------------------------
-- Portable month key
--   substr(order_date,1,7)  ->  'YYYY-MM'
--   works in SQLite and PostgreSQL, and avoids DATE_TRUNC,
--   which is PostgreSQL-only.
-- ------------------------------------------------------------

-- PostgreSQL notes, if you move this to a server:
--   INTEGER PRIMARY KEY            ->  SERIAL PRIMARY KEY
--   TEXT  (dates)                  ->  DATE
--   NUMERIC(12,2)                  ->  NUMERIC(12,2)  (unchanged)
--   substr(order_date, 1, 7)       ->  to_char(order_date, 'YYYY-MM')

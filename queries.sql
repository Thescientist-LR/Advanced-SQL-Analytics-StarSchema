-- ============================================================
--  Five analytical queries over the star schema.
--  Each one is preceded by a marker line so run_queries.py can
--  execute and label them individually.
-- ============================================================

-- @query 1 | Customer spending rank within segment
-- Technique: CTE + DENSE_RANK()
-- Value: top spenders per segment, with no gaps in the ranking when ties exist.
WITH spend AS (
    SELECT c.segment,
           c.customer_name,
           SUM(f.order_total) AS total_spend
    FROM dim_customers c
    JOIN fact_orders   f ON f.customer_id = c.customer_id
    GROUP BY c.customer_id, c.segment, c.customer_name
)
SELECT segment,
       customer_name,
       ROUND(total_spend, 2) AS total_spend,
       DENSE_RANK() OVER (PARTITION BY segment ORDER BY total_spend DESC) AS rank_in_segment
FROM spend
ORDER BY segment, rank_in_segment;

-- @query 2 | Month-over-month revenue growth
-- Technique: CTE + LAG()
-- Value: every month's revenue against the previous month, with the % change.
WITH monthly AS (
    SELECT substr(order_date, 1, 7) AS month,
           SUM(order_total)         AS revenue
    FROM fact_orders
    GROUP BY month
)
SELECT month,
       ROUND(revenue, 2) AS revenue,
       ROUND(LAG(revenue) OVER (ORDER BY month), 2) AS previous_month,
       ROUND(revenue - LAG(revenue) OVER (ORDER BY month), 2) AS change,
       ROUND((revenue / LAG(revenue) OVER (ORDER BY month) - 1) * 100, 1) AS pct_change
FROM monthly
ORDER BY month;

-- @query 3 | Running cumulative revenue by region
-- Technique: SUM() OVER (PARTITION BY ... ORDER BY ...)
-- Value: accumulation of revenue inside each region, month by month.
WITH region_month AS (
    SELECT c.region,
           substr(f.order_date, 1, 7) AS month,
           SUM(f.order_total)         AS revenue
    FROM dim_customers c
    JOIN fact_orders   f ON f.customer_id = c.customer_id
    GROUP BY c.region, month
)
SELECT region,
       month,
       ROUND(revenue, 2) AS revenue,
       ROUND(SUM(revenue) OVER (PARTITION BY region ORDER BY month
                                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS running_total
FROM region_month
ORDER BY region, month;

-- @query 4 | Top 3 customers per region
-- Technique: multiple CTEs + ROW_NUMBER()
-- Value: the VIP list per region — note ROW_NUMBER rather than RANK,
--        so exactly three rows come back per region even with ties.
WITH spend AS (
    SELECT c.customer_id,
           c.customer_name,
           c.region,
           SUM(f.order_total) AS total_spend
    FROM dim_customers c
    JOIN fact_orders   f ON f.customer_id = c.customer_id
    GROUP BY c.customer_id, c.customer_name, c.region
),
ranked AS (
    SELECT region,
           customer_name,
           total_spend,
           ROW_NUMBER() OVER (PARTITION BY region ORDER BY total_spend DESC) AS rn
    FROM spend
)
SELECT region,
       rn AS position,
       customer_name,
       ROUND(total_spend, 2) AS total_spend
FROM ranked
WHERE rn <= 3
ORDER BY region, position;

-- @query 5 | Customer revenue quartiles
-- Technique: NTILE(4)
-- Value: splits the customer base into four spending quartiles — the
--        crude version of a CLV band, useful before you own real CLV data.
WITH spend AS (
    SELECT c.customer_id,
           c.customer_name,
           SUM(f.order_total) AS total_spend
    FROM dim_customers c
    JOIN fact_orders   f ON f.customer_id = c.customer_id
    GROUP BY c.customer_id, c.customer_name
)
SELECT customer_name,
       ROUND(total_spend, 2) AS total_spend,
       NTILE(4) OVER (ORDER BY total_spend DESC) AS quartile
FROM spend
ORDER BY quartile, total_spend DESC;

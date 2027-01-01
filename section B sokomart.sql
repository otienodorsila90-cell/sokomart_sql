--Section B — Window functions
--Question 6 — County leaderboards (Medium)
--Scenario. Each county manager wants their top 3 customers by lifetime revenue.
--Task. Compute every customer's lifetime revenue (completed orders), rank customers within
--their county with DENSE_RANK(), and keep ranks 1–3. Order by county, rank, customer_id.
--Required concept. DENSE_RANK() OVER (PARTITION BY … ORDER BY …) over a CTE.
--Expected output. county, county_rank, customer_id, full_name, total_spent


WITH customer_revenue AS (
    SELECT
        c.county,
        c.customer_id,
        c.first_name || ' ' || c.last_name AS full_name,
        SUM(o.total_amount) AS total_spent
    FROM customers c
    JOIN orders o USING (customer_id)
    WHERE o.order_status = 'completed'
    GROUP BY
        c.county,
        c.customer_id,
        c.first_name,
        c.last_name
),
county_ranking AS (
    SELECT
        county,
        DENSE_RANK() OVER (
            PARTITION BY county
            ORDER BY total_spent DESC
        ) AS county_rank,
        customer_id,
        full_name,
        total_spent
    FROM customer_revenue
)
SELECT
    county,
    county_rank,
    customer_id,
    full_name,
    total_spent
FROM county_ranking
WHERE county_rank <= 3
ORDER BY county, county_rank, customer_id;



--Question 7 — Best sellers per category, 2025 (Medium)
--Scenario. Category buyers are planning 2026 stock and want 2025's top 3 products in each category.
--Task. 2025 revenue and units sold per product (completed orders in 2025), numbered within
--category by revenue with ROW_NUMBER() (tie-break on product_id). Keep 1–3.
--Required concept. ROW_NUMBER() top-N per group.
--Expected output. category, rank_in_category, product_id, product_name, revenue, units_sold (15 rows)

WITH product_sales_2025 AS (
    SELECT
        p.category,p.product_id,p.product_name,SUM(oi.line_total) AS revenue,SUM(oi.quantity) AS units_sold
    FROM products AS p
    JOIN order_items AS oi
        ON oi.product_id = p.product_id
    JOIN orders AS o
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= DATE '2025-01-01'
      AND o.order_date < DATE '2026-01-01'
    GROUP BY p.category,p.product_id,p.product_name),
ranked_products AS (
    SELECT
        category,
        ROW_NUMBER() OVER (
            PARTITION BY category
            ORDER BY revenue DESC, product_id ASC
        ) AS rank_in_category,
        product_id, product_name, revenue,units_sold
    FROM product_sales_2025
)
SELECT
    category,rank_in_category,product_id,product_name,revenue,units_sold
FROM ranked_products
WHERE rank_in_category <= 3
ORDER by category,rank_in_category, product_id;

--Question 8 — Month-over-month growth (Medium)
--Scenario. The CEO's dashboard shows revenue growth versus the previous month.
--Task. Monthly revenue for every month in the data (January 2025 – October 2026), the
--previous month's revenue with LAG(), and growth %. The first month has no previous month (NULL).
--Required concept. LAG(), NULLIF to avoid division by zero.
--Expected output. month, revenue, prev_month_revenue, growth_pct (22 rows)


WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_date)::date AS month,
        SUM(oi.line_total) AS revenue
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= DATE '2025-01-01'
      AND o.order_date <  DATE '2026-11-01'
    GROUP BY DATE_TRUNC('month', o.order_date)
)
SELECT
    month,
    revenue,
    LAG(revenue) OVER (ORDER BY month) AS prev_month_revenue,
    ROUND(
        (
            (revenue - LAG(revenue) OVER (ORDER BY month))
            / NULLIF(LAG(revenue) OVER (ORDER BY month), 0)
        ) * 100,
        2
    ) AS growth_pct
FROM monthly_revenue
ORDER BY month;

--Question 9 — Is each order bigger than the last? (Hard)
--Scenario. Customer success in Nyeri wants to see whether customers are spending more or less per order through 2026.
--Task. For customers living in Nyeri, list every completed order placed in 2026, with
--the customer's previous 2026 completed order amount (total_amount), the change, and a
--direction label first order / up / down / same. Order by customer, then order date. Then a
--summary query: total rows, distinct customers, first orders, orders bigger than the previous,
--orders smaller than the previous.
--Required concept. LAG() OVER (PARTITION BY customer_id ORDER BY order_date).
--Expected output. customer_id, order_id, order_date, total_amount, previous_order_amount, change_amount, direction


WITH nyeri_orders AS (
    SELECT
        o.customer_id,
        o.order_id,
        o.order_date,
        o.total_amount,
        LAG(o.total_amount) OVER (
            PARTITION BY o.customer_id
            ORDER BY o.order_date, o.order_id
        ) AS previous_order_amount
    FROM orders o
    JOIN customers c
        ON c.customer_id = o.customer_id
    WHERE c.county = 'Nyeri'
      AND o.order_status = 'completed'
      AND o.order_date >= DATE '2026-01-01'
      AND o.order_date <  DATE '2027-01-01')
SELECT
    customer_id,order_id,order_date,total_amount,previous_order_amount,
    total_amount - previous_order_amount AS change_amount,
    CASE
        WHEN previous_order_amount IS NULL THEN 'first order'
        WHEN total_amount > previous_order_amount THEN 'up'
        WHEN total_amount < previous_order_amount THEN 'down'
        ELSE 'same'
    END AS direction
FROM nyeri_orders
ORDER BY customer_id, order_date, order_id;




--Question 10 — Year-to-date revenue (Medium)
--Scenario. Finance reports cumulative revenue that restarts every January.
--Task. Monthly revenue with a running total that resets each calendar year, and a second running
--total that never resets. Use an explicit frame (ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW).
--Required concept. SUM() OVER (PARTITION BY year ORDER BY month ROWS …).
--Expected output. year, month, monthly_revenue, running_revenue_ytd, running_revenue_all_time (22 rows)

WITH monthly_revenue AS (
    SELECT
        EXTRACT(YEAR FROM o.order_date)::int AS year,
        DATE_TRUNC('month', o.order_date)::date AS month,
        SUM(oi.line_total) AS monthly_revenue
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= DATE '2025-01-01'
      AND o.order_date <  DATE '2026-11-01'
    GROUP BY
        EXTRACT(YEAR FROM o.order_date),
        DATE_TRUNC('month', o.order_date))
SELECT
    year,month,monthly_revenue,
    SUM(monthly_revenue) OVER (
        PARTITION BY year
        ORDER BY month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_revenue_ytd,
    SUM(monthly_revenue) OVER (
        ORDER BY month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_revenue_all_time
FROM monthly_revenue
ORDER BY month;
set search_path to sokomart;
D1-- List products whose unit_price is above the average unit_price of all products. Show the 10 most expensive,
-- then on a second query the count. Scalar subquery in WHERE and SELECT

select * from products;

select product_id, product_name, category, unit_price,(SELECT AVG(unit_price) FROM products) AS overall_avg_price  from products p 
where unit_price >(select avg(unit_price) from products)
order by unit_price desc
limit 10;

--D2List customers living in Mombasa who placed at least one order (any status) in December 2025.
select * from customers;
select first_name||' '||last_name as customer_name from customers c
where county in (select county from customers where county ='Mombasa')
and customer_id in (select customer_id from orders  where order_date >= '2025-12-01' and order_date >= '2025-12-01');

--D3How many customers living in Kisumu have at least one payment with payment_status = 'failed'?


select count(*) AS total_customers from customers c
where c.county = 'Kisumu'
and exists ( select 1 from orders o
    join payment_staging ps
        on o.order_id = ps.order_id
    where o.customer_id = c.customer_id
    and ps.payment_status = 'failed');

--D4For each order_status, show the number of orders, the average number of lines per order and the average number of units per order.
-- Compute the per-order figures in a subquery in FROM.
select * from orders;

select o.order_status, count(*) as number_of_orders, avg(oi.line_total) as avg_lines_per_order from orders o
join order_items oi using (order_id)
group by order_status;

--D5Top 5 shipping counties by number of completed orders in 2026. Put the filtered orders in a CTE.
--Single CTE.	shipping_county, completed_orders
select * from orders;
with shipping_counties as (
select o.shipping_county,o.order_status ,o.order_date from orders o
where order_status = 'completed' and order_date between '2026-01-01' and '2026-12-31')
select shipping_county,order_date,order_status from shipping_counties;

--D6For 2025: completed orders per month, the 2025 monthly average, and whether each month is above average or at/below average.
-- Use two CTEs (monthly counts, then the stats).Chained CTEs	month, completed_orders, avg_per_month, vs_average (12 rows)

select * from orders;

WITH monthly_counts AS (
    SELECT
        DATE_TRUNC('month', order_date)::date AS month,
        COUNT(*) AS completed_orders
    FROM orders
    WHERE order_status = 'completed'
      AND order_date >= '2025-01-01'
      AND order_date < '2026-01-01'
    GROUP BY DATE_TRUNC('month', order_date)
),
monthly_stats AS (
    SELECT
        month,
        completed_orders,
        ROUND(AVG(completed_orders) OVER (), 2) AS avg_per_month
    FROM monthly_counts
)
SELECT
    month,
    completed_orders,
    avg_per_month,
    CASE
        WHEN completed_orders > avg_per_month THEN 'above average'
        ELSE 'at/below average'
    END AS vs_average
FROM monthly_stats
ORDER BY month;

--D7Write sokomart.fn_order_count(p_customer_id INTEGER) RETURNS INTEGER — the number of orders (any status) a customer has. 
--Call it for customer 177 and for a customer that does not exist (-1).
CREATE OR REPLACE FUNCTION sokomart.fn_order_count(p_customer_id INTEGER)
RETURNS INTEGER
LANGUAGE sql
AS $$
    SELECT COUNT(*)::INTEGER
    FROM sokomart.orders
    WHERE customer_id = p_customer_id;
$$;

SELECT
    sokomart.fn_order_count(177) AS customer_177_orders,
    sokomart.fn_order_count(-1)  AS nonexistent_customer_orders;
 --D9Beauty products whose stock_quantity is below the average Beauty stock. Put the Beauty products in a CTE and compare with a scalar subquery on that CTE.
 --	CTE + scalar subquery	product_id, product_name, stock_quantity, beauty_avg_stock
WITH beauty_products AS (
    SELECT product_id,product_name, stock_quantity
    FROM products
    WHERE category = 'Beauty')
SELECT product_id,product_name,stock_quantity, (SELECT ROUND(AVG(stock_quantity), 2) FROM beauty_products) AS beauty_avg_stock
FROM beauty_products
WHERE stock_quantity < (SELECT AVG(stock_quantity) FROM beauty_products)
ORDER BY stock_quantity ASC, product_id;




----SECTION B
--Marketing wants to invite 2025's above-average customers to a loyalty launch.
--Task. In a CTE, compute each customer's 2025 revenue (completed orders placed in 2025).
--List the customers whose 2025 revenue is above the average 2025 revenue of customers who
--bought in 2025. Get the average with a subquery (or a second CTE) over the first CTE — not
--a hard-coded number. Order by total_spent_2025 descending. Then, in a second query, give
--the number of customers who bought in 2025, the average, and the number of rows your main query returns.
--Required concept. CTE + scalar subquery over the CTE.
--Expected output. customer_id, full_name, county, total_spent_2025, avg_spent_2025, amount_above_avg

select * from customers; 
select * from orders;
WITH customer_2025_revenue AS (
    SELECT  c.customer_id,c.first_name || ' ' || c.last_name AS customer_name,SUM(o.total_amount) AS total_spent_2025
    FROM customers c
    JOIN orders o USING (customer_id)
    WHERE o.order_date >= '2025-01-01'
      AND o.order_date < '2026-01-01'
      AND o.order_status = 'completed'
    GROUP BY c.customer_id, c.first_name, c.last_name)
SELECT  customer_id,customer_name,total_spent_2025
FROM customer_2025_revenue
WHERE total_spent_2025 > (
    SELECT AVG(total_spent_2025) 
    FROM customer_2025_revenue)
ORDER BY total_spent_2025 DESC;



WITH customer_2025_revenue AS (
    SELECT  c.customer_id,SUM(o.total_amount) AS total_spent_2025
    FROM customers c
    JOIN orders o USING (customer_id)
    WHERE o.order_date >= '2025-01-01'
      AND o.order_date < '2026-01-01'
      AND o.order_status = 'completed'
    GROUP BY c.customer_id)
SELECT 
    COUNT(*) AS total_2025_customers,
    ROUND(AVG(total_spent_2025), 2) AS avg_spent_2025,
    COUNT(*) FILTER (
        WHERE total_spent_2025 > (SELECT AVG(total_spent_2025) FROM customer_2025_revenue)
    ) AS customers_above_avg
FROM customer_2025_revenue;

--Question 2 — Premium-priced products (Medium)
--Scenario. The pricing team wants every active product that is priced above the average
--price of its own category.
--Task. Use a correlated subquery that computes the category average for each product's
--category (average over all products in the category, any status). Show the gap. Order by
--category, then price_gap descending. Add a second query counting the rows per category.
--Required concept. Correlated subquery (in WHERE and in SELECT). No window functions.
--Expected output. product_id, product_name, category, unit_price, category_avg_price, price_gap
select  p.product_id, p.product_name, p.category, p.unit_price,
    ROUND((SELECT AVG(p2.unit_price)
        FROM products p2
        WHERE p2.category = p.category
    ), 2) AS category_avg_price,
    ROUND(p.unit_price - (
        SELECT AVG(p2.unit_price)
        FROM products p2
        WHERE p2.category = p.category
    ), 2) AS price_gap
FROM products p
WHERE p.product_status = 'active'
  AND p.unit_price > (
      SELECT AVG(p2.unit_price)
      FROM products p2
      WHERE p2.category = p.category
  )
ORDER BY p.category ASC, price_gap DESC;



SELECT
    p.category,
    COUNT(*) AS matching_products_count
FROM products p
WHERE p.product_status = 'active'
  AND p.unit_price > (
      SELECT AVG(p2.unit_price)
      FROM products p2
      WHERE p2.category = p.category
  )
GROUP BY p.category
ORDER BY p.category ASC;
--Question 3 — 2026 monthly profit and loss (Medium)
--Scenario. Finance needs a monthly P&L for January–October 2026.
--Task. Build it with at least three chained CTEs: (1) the completed order lines with
--their month and line cost; (2) monthly revenue and cost; (3) gross profit. Final SELECT adds
--the margin. One row per month, in month order.
--Required concept. Multiple chained CTEs.
--Expected output. month, revenue, cost, gross_profit, margin_pct (10 rows)
WITH order_lines_2026 AS (
    SELECT
        TO_CHAR(DATE_TRUNC('month', o.order_date), 'YYYY-MM') AS month,
        oi.line_total::NUMERIC AS line_revenue,
        (oi.quantity * p.cost_price)::NUMERIC AS line_cost
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    JOIN products p
        ON p.product_id = oi.product_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= '2026-01-01'
      AND o.order_date <  '2026-11-01'),
monthly_totals AS (
    SELECT month,SUM(line_revenue)::NUMERIC AS revenue,SUM(line_cost)::NUMERIC AS cost
    FROM order_lines_2026
    GROUP BY month),
monthly_profit AS (select month,revenue, cost,(revenue - cost)::NUMERIC AS gross_profit
    FROM monthly_totals)
SELECT
    month, revenue, cost,gross_profit,
    ROUND((100.0 * gross_profit / NULLIF(revenue, 0))::NUMERIC, 2) AS margin_pct
FROM monthly_profit
ORDER BY month;
--Question 4 — Cross-category shoppers in Nakuru (Medium)
--Scenario. The Nakuru regional manager wants customers who already shop across several
--departments, for a bundle campaign.
--Task. In a derived table (a subquery in FROM), compute for every customer the number of
--distinct product categories in their completed orders and their total revenue. Join it to
--customers and keep customers living in Nakuru with 3 or more categories. Order by
--category_count descending, then total_spent descending. Second query: how many Nakuru
--customers qualify, and how many of them bought from all five categories.
--Required concept. Derived table, COUNT(DISTINCT …).
--Expected output. customer_id, full_name, county, category_count, total_spent
SELECT
    c.customer_id,c.first_name || ' ' || c.last_name AS full_name, c.county,stats.category_count, stats.total_spent
FROM customers c
JOIN (
    SELECT o.customer_id,COUNT(DISTINCT p.category) AS category_count,SUM(oi.line_total)::NUMERIC AS total_spent
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    JOIN products p
        ON p.product_id = oi.product_id
    WHERE o.order_status = 'completed'
    GROUP BY o.customer_id) AS stats
    ON stats.customer_id = c.customer_id
WHERE c.county = 'Nakuru'
  AND stats.category_count >= 3
ORDER BY stats.category_count DESC, stats.total_spent DESC;

-- Second query 
SELECT
    COUNT(*) FILTER (WHERE stats.category_count >= 3) AS qualifying_nakuru_customers,
    COUNT(*) FILTER (WHERE stats.category_count >= 5) AS all_five_categories_customers
FROM customers c
JOIN (
    SELECT
        o.customer_id,
        COUNT(DISTINCT p.category) AS category_count
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    JOIN products p
        ON p.product_id = oi.product_id
    WHERE o.order_status = 'completed'
    GROUP BY o.customer_id
) AS stats
    ON stats.customer_id = c.customer_id
WHERE c.county = 'Nakuru';

--Question 5 — Products nobody has ordered (Easy)
--Scenario. The warehouse is reviewing shelf space: which products have never appeared on any order (any status)?
--Task. Use NOT EXISTS (or LEFT JOIN … IS NULL). NOT IN is not allowed — it returns
--nothing at all if the subquery ever yields a NULL. Order by category, then product name.
--Required concept. Anti-join with NOT EXISTS.
--Expected output. product_id, product_name, category, product_status, stock_quantity, created_at

select * from order_items;
select * from products;
select p.category,p.product_id,p.product_status,p.stock_quantity,p.created_at,p.product_name
from products p
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = p.product_id
)
ORDER BY p.category, p.product_name;

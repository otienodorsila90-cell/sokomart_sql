/*Section C — Advanced aggregation with subqueries
Question 11 — Customer tiers (Medium)
Scenario. The loyalty programme has four tiers by lifetime revenue:
Platinum ≥ KES 1,000,000; Gold ≥ 500,000; Silver ≥ 100,000; Bronze below 100,000.
Task. For customers with at least one completed order: compute lifetime revenue in an inner
derived table, assign the tier with CASE in a second derived table around it, then aggregate
per tier. revenue_share_pct is the tier's share of total completed revenue — compute that total
with a scalar subquery. Order from Platinum to Bronze.
Required concept. Nested derived tables, CASE, scalar subquery.
Expected output. tier, customer_count, min_spent, max_spent, avg_spent, revenue_share_pct (4 rows)*/
SET search_path TO sokomart, public;

SELECT
    t.tier,COUNT(*)::INTEGER AS customer_count, MIN(t.lifetime_revenue)::NUMERIC AS min_spent, MAX(t.lifetime_revenue)::NUMERIC AS max_spent,
    ROUND(AVG(t.lifetime_revenue)::NUMERIC, 2) AS avg_spent,
    ROUND((100.0 * SUM(t.lifetime_revenue) / NULLIF((
            SELECT SUM(oi.line_total)::NUMERIC
            FROM orders o
            JOIN order_items oi
                ON oi.order_id = o.order_id
            WHERE o.order_status = 'completed' ), 0))::NUMERIC, 2) AS revenue_share_pct
FROM (
    SELECT
        c.customer_id,c.lifetime_revenue,
        CASE
            WHEN c.lifetime_revenue >= 1000000 THEN 'Platinum'
            WHEN c.lifetime_revenue >= 500000  THEN 'Gold'
            WHEN c.lifetime_revenue >= 100000  THEN 'Silver'
            ELSE 'Bronze'
        END AS tier
    FROM (
        SELECT
            o.customer_id,
            SUM(oi.line_total)::NUMERIC AS lifetime_revenue
        FROM orders o
        JOIN order_items oi
            ON oi.order_id = o.order_id
        WHERE o.order_status = 'completed'
        GROUP BY o.customer_id) AS c ) AS t
GROUP BY t.tier
ORDER BY
    CASE t.tier
        WHEN 'Platinum' THEN 1
        WHEN 'Gold'     THEN 2
        WHEN 'Silver'   THEN 3
        WHEN 'Bronze'   THEN 4
    END;



/*Question 12 — What did Mombasa buy in October? (Medium)
Scenario. The Mombasa team wants a one-line shopping list per customer for October 2026.
Task. For customers living in Mombasa who have at least one non-cancelled order placed
in October 2026 (check this with EXISTS), list the distinct products on those October orders
as one string, alphabetical, separated by '; '. Order by product_count descending, then
customer_id. Second query: the number of customers that qualify.
Required concept. STRING_AGG(DISTINCT … ORDER BY …), EXISTS.
Expected output. customer_id, full_name, product_count, products_ordered*/
 SELECT
    c.customer_id,c.first_name || ' ' || c.last_name AS full_name,COUNT(DISTINCT p.product_id) AS product_count,
    STRING_AGG(DISTINCT p.product_name, '; ' ORDER BY p.product_name) AS products_ordered
FROM customers c
JOIN orders o
    ON o.customer_id = c.customer_id
JOIN order_items oi
    ON oi.order_id = o.order_id
JOIN products p
    ON p.product_id = oi.product_id
WHERE c.county = 'Mombasa'
  AND o.order_status <> 'cancelled'
  AND o.order_date >= '2026-10-01'
  AND o.order_date < '2026-11-01'
  AND EXISTS (
      SELECT 1
      FROM orders o2
      WHERE o2.customer_id = c.customer_id
        AND o2.order_status <> 'cancelled'
        AND o2.order_date >= '2026-10-01'
        AND o2.order_date < '2026-11-01' )
GROUP BY
    c.customer_id, c.first_name, c.last_name
ORDER BY
    product_count DESC,
    c.customer_id ASC;       
        

/*Question 13 — Payment health by method, 2026 (Medium)
Scenario. The payments team suspects one channel fails more often than the others.
Task. Put 2026 payments (by payment_date) in a CTE. Per payment_method: total payments,
successful, failed, pending (each with COUNT(*) FILTER (WHERE …)), success rate %, and the total
amount of failed payments. Order by total_payments descending.
Required concept. FILTER clause, CTE.
Expected output. payment_method, total_payments, successful, failed, pending, success_rate_pct, failed_amount (4 rows)*/

WITH payments_2026 AS (
    select payment_method, payment_status,amount
    FROM payments
    WHERE payment_date >= '2026-01-01'
      AND payment_date < '2027-01-01'
)
SELECT
    payment_method,
    COUNT(*) AS total_payments,
    COUNT(*) FILTER (WHERE payment_status = 'successful') AS successful,
    COUNT(*) FILTER (WHERE payment_status = 'failed') AS failed,
    COUNT(*) FILTER (WHERE payment_status = 'pending') AS pending,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE payment_status = 'successful')
        / NULLIF(COUNT(*), 0),
        2
    ) AS success_rate_pct,
    COALESCE(SUM(amount) FILTER (WHERE payment_status = 'failed'), 0) AS failed_amount
FROM payments_2026
GROUP BY payment_method
ORDER BY total_payments DESC;

/*Question 14 — Which departments carry the profit? (Medium)
Scenario. The board asks which categories earned more gross profit than the average
category in 2025.
Task. CTE with 2025 revenue and gross profit per category. Return only the categories whose
gross profit is above the average category gross profit (use a scalar subquery on the CTE —
not a hard-coded number). Show the margin and how far above the average each one is, in %.
Order by gross_profit descending.
Required concept. CTE + scalar subqueries in SELECT and WHERE.
Expected output. category, revenue, gross_profit, margin_pct, avg_category_gross_profit, pct_above_avg*/

WITH category_2025 AS (
    SELECT
        p.category,
        SUM(oi.line_total) AS revenue,
        SUM(oi.line_total) - SUM(oi.quantity * p.cost_price) AS gross_profit
    FROM sokomart.orders o
    JOIN sokomart.order_items oi
        ON oi.order_id = o.order_id
    JOIN sokomart.products p
        ON p.product_id = oi.product_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= '2025-01-01'
      AND o.order_date < '2026-01-01'
    GROUP BY p.category)
SELECT
    category,revenue,gross_profit,
    ROUND(100.0 * gross_profit / NULLIF(revenue, 0),2) AS margin_pct,
    ROUND(
        (SELECT AVG(gross_profit) FROM category_2025),
        2 ) AS avg_category_gross_profit,
    ROUND(100.0 * (gross_profit - (SELECT AVG(gross_profit) FROM category_2025))
        / NULLIF((SELECT AVG(gross_profit) FROM category_2025), 0),2 ) AS pct_above_avg
FROM category_2025
WHERE gross_profit > (SELECT AVG(gross_profit) FROM category_2025)
ORDER BY gross_profit DESC;

/*Question 15 — One sales table with subtotals (Hard)
Scenario. Regional heads want 2026 revenue for Nairobi, Mombasa, Kisumu, Nakuru and Uasin Gishu
by category, with county subtotals, category subtotals and a grand total — in one query.
Task. CTE with the 2026 completed order lines for those five shipping counties. Aggregate
with GROUPING SETS ((county, category), (county), (category), ()). Label each row with
GROUPING(): county x category, county total, category total, grand total; show
ALL COUNTIES / ALL CATEGORIES instead of NULL. order_count = distinct orders.
Required concept. GROUPING SETS, GROUPING().
Expected output. grouping_level, county, category, revenue, order_count (36 rows)*/

WITH order_lines_2026 AS (
    SELECT
        o.shipping_county AS county,p.category,o.order_id,oi.line_total
    FROM sokomart.orders o
    JOIN sokomart.order_items oi
        ON oi.order_id = o.order_id
    JOIN sokomart.products p
        ON p.product_id = oi.product_id
    WHERE o.order_status = 'completed'
      AND o.order_date >= '2026-01-01'
      AND o.order_date < '2027-01-01'
      AND o.shipping_county IN ( 'Nairobi','Mombasa','Kisumu', 'Nakuru', 'Uasin Gishu'))
SELECT
    CASE
        WHEN GROUPING(county) = 0 AND GROUPING(category) = 0 THEN 'county x category'
        WHEN GROUPING(county) = 0 AND GROUPING(category) = 1 THEN 'county total'
        WHEN GROUPING(county) = 1 AND GROUPING(category) = 0 THEN 'category total'
        ELSE 'grand total'
    END AS grouping_level,
    COALESCE(county, 'ALL COUNTIES') AS county,
    COALESCE(category, 'ALL CATEGORIES') AS category,
    SUM(line_total) AS revenue,
    COUNT(DISTINCT order_id) AS order_count
FROM order_lines_2026
GROUP BY GROUPING SETS (
    (county, category),
    (county),
    (category),
    ()
)
ORDER BY
    GROUPING(county),
    GROUPING(category),
    county NULLS LAST,
    category NULLS LAST;

/*Section D — Views, functions, stored procedures and triggers
All objects go in schema sokomart. Use CREATE OR REPLACE so your file can be re-run.
After every CALL, run a SELECT that proves what changed and screenshot it.*/

/*Question 16 — Customer summary view and monthly category materialized view (Medium)
Scenario. Analysts keep rewriting the same customer and category queries.
Task.
(a) Create the view sokomart.v_customer_purchase_summary, built on CTEs, with one row for
every customer — including the ones with no completed orders (0 orders, 0 spent, NULL dates).
days_since_last_order is counted to 31 October 2026. Then: the top 10 customers living in
Kiambu by lifetime_spent; and a query returning the number of rows in the view and the number
of customers with completed_orders = 0.*/

CREATE OR REPLACE VIEW sokomart.v_customer_purchase_summary AS
WITH completed_orders AS (
    select o.order_id,o.customer_id,o.order_date, COALESCE(SUM(oi.line_total), 0) AS order_total
    FROM sokomart.orders o
    LEFT JOIN sokomart.order_items oi
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'completed'
    GROUP BY
        o.order_id,
        o.customer_id,
        o.order_date),
customer_stats AS (
    SELECT
        customer_id,
        COUNT(order_id) AS completed_orders,
        COALESCE(SUM(order_total), 0) AS lifetime_spent,
        ROUND(AVG(order_total), 2) AS avg_order_value,
        MIN(order_date)::DATE AS first_order_date,
        MAX(order_date)::DATE AS last_order_date
    FROM completed_orders
    GROUP BY customer_id
)
SELECT
    c.customer_id,c.first_name || ' ' || c.last_name AS full_name, c.county,c.registration_date,COALESCE(cs.completed_orders, 0) AS completed_orders,
    COALESCE(cs.lifetime_spent, 0) AS lifetime_spent,cs.avg_order_value,cs.first_order_date, cs.last_order_date,
    CASE
        WHEN cs.last_order_date IS NOT NULL
            THEN (DATE '2026-10-31' - cs.last_order_date)
        ELSE NULL
    END AS days_since_last_order
FROM sokomart.customers c
LEFT JOIN customer_stats cs
    ON cs.customer_id = c.customer_id;

SELECT
    customer_id,full_name,county,  registration_date,completed_orders,lifetime_spent,avg_order_value,first_order_date,last_order_date,days_since_last_order
FROM v_customer_purchase_summary
WHERE county = 'Kiambu'
ORDER BY lifetime_spent DESC, customer_id ASC
LIMIT 10;

SELECT
    COUNT(*) AS total_customers, COUNT(*) FILTER (WHERE completed_orders = 0) AS zero_completed_order_customers
FROM sokomart.v_customer_purchase_summary;
--(b) Create the materialized view sokomart.mv_monthly_category_sales: one row per month and
--category for completed orders, with a unique index on (sales_month, category). Show the
--December 2025 rows ordered by revenue.
--Required concept. CREATE VIEW over CTEs + LEFT JOIN; CREATE MATERIALIZED VIEW.
--Expected output.
--(a) customer_id, full_name, county, registration_date, completed_orders, lifetime_spent, avg_order_value, first_order_date, last_order_date, days_since_last_order
--(b) sales_month, category, orders, units_sold, revenue, gross_profit

DROP MATERIALIZED VIEW IF EXISTS sokomart.mv_monthly_category_sales;

CREATE MATERIALIZED VIEW sokomart.mv_monthly_category_sales AS
SELECT
    TO_CHAR(DATE_TRUNC('month', o.order_date), 'YYYY-MM') AS sales_month,
    p.category,
    COUNT(DISTINCT o.order_id) AS orders,
    COALESCE(SUM(oi.quantity), 0) AS units_sold,
    COALESCE(SUM(oi.line_total), 0) AS revenue,
    COALESCE(SUM(oi.line_total) - SUM(oi.quantity * p.cost_price), 0) AS gross_profit
FROM sokomart.orders o
JOIN sokomart.order_items oi
    ON oi.order_id = o.order_id
JOIN sokomart.products p
    ON p.product_id = oi.product_id
WHERE o.order_status = 'completed'
GROUP BY
    DATE_TRUNC('month', o.order_date),
    p.category;

CREATE UNIQUE INDEX ux_mv_monthly_category_sales_month_category
    ON sokomart.mv_monthly_category_sales (sales_month, category);

SELECT
    sales_month,
    category,
    orders,
    units_sold,
    revenue,
    gross_profit
FROM sokomart.mv_monthly_category_sales
WHERE sales_month = '2025-12'
ORDER BY revenue DESC, category ASC;

/*Question 17 — Function: customer spend for a date range (Medium)
Scenario. Customer care needs "how much has this customer spent between these dates?" on demand.
Task. Write sokomart.fn_customer_spend(p_customer_id INTEGER, p_start_date DATE, p_end_date DATE) RETURNS NUMERIC — completed revenue for orders placed from p_start_date to p_end_date
inclusive of the whole end day. Return 0 (not NULL) when there is nothing. Raise an exception
when the end date is before the start date. Then:

Call it for customer 4000 for: 2025; Jan–Oct 2026; 1 Jan 2025–31 Oct 2026; December 2025; and for customer -1.
Show that the all-time value equals lifetime_spent for customer 4000 in your Q16 view.
Use it inside a query: top 5 customers living in Nairobi by December 2025 spend.
Show the exception for ('2026-02-01', '2026-01-01').
Required concept. PL/pgSQL function with parameters, validation, RAISE EXCEPTION.
Expected output. (1) five numbers; (2) customer_id, lifetime_spent, fn_value, matches;
(3) customer_id, full_name, december_2025_spend; (4) the error message.*/


CREATE OR REPLACE FUNCTION sokomart.fn_customer_spend(
    p_customer_id INTEGER,
    p_start_date  DATE,
    p_end_date    DATE
)
RETURNS NUMERIC
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_spend NUMERIC;
BEGIN
    IF p_end_date < p_start_date THEN
        RAISE EXCEPTION 'Invalid date range: p_end_date (%) cannot be before p_start_date (%)',
            p_end_date, p_start_date;
    END IF;

    SELECT COALESCE(SUM(oi.line_total), 0)
    INTO v_total_spend
    FROM sokomart.orders o
    JOIN sokomart.order_items oi
        ON oi.order_id = o.order_id
    WHERE o.customer_id = p_customer_id
      AND o.order_status = 'completed'
      AND o.order_date >= p_start_date::TIMESTAMP
      AND o.order_date < (p_end_date + 1)::TIMESTAMP;

    RETURN COALESCE(v_total_spend, 0);
END;
$$;

SELECT
    sokomart.fn_customer_spend(4000, DATE '2025-01-01', DATE '2025-12-31') AS spend_2025,
    sokomart.fn_customer_spend(4000, DATE '2026-01-01', DATE '2026-10-31') AS spend_jan_oct_2026,
    sokomart.fn_customer_spend(4000, DATE '2025-01-01', DATE '2026-10-31') AS spend_jan_2025_oct_2026,
    sokomart.fn_customer_spend(4000, DATE '2025-12-01', DATE '2025-12-31') AS spend_dec_2025,
    sokomart.fn_customer_spend(-1,   DATE '2025-01-01', DATE '2026-12-31') AS spend_customer_neg_1;

SELECT
    v.customer_id,
    v.lifetime_spent,
    sokomart.fn_customer_spend(v.customer_id, DATE '1900-01-01', DATE '9999-12-31') AS fn_value,
    (
        v.lifetime_spent = sokomart.fn_customer_spend(v.customer_id, DATE '1900-01-01', DATE '9999-12-31')
    ) AS matches
FROM sokomart.v_customer_purchase_summary v
WHERE v.customer_id = 4000;

SELECT
    c.customer_id,
    c.first_name || ' ' || c.last_name AS full_name,
    sokomart.fn_customer_spend(c.customer_id, DATE '2025-12-01', DATE '2025-12-31') AS december_2025_spend
FROM sokomart.customers c
WHERE c.county = 'Nairobi'
ORDER BY december_2025_spend DESC, c.customer_id ASC
LIMIT 5;



/*Question 18 — Procedure: change a price and keep its history (Medium)
Scenario. The supplier of Pwani Golden Cooking Oil 3L (product 71) has raised prices.
Every price change must be recorded.
Task. Write sokomart.sp_update_product_price(p_product_id INTEGER, p_new_price NUMERIC, p_reason VARCHAR).
It must: lock the product row (SELECT … FOR UPDATE); raise an exception if the product does not
exist, if the new price is ≤ 0, or if it is below the product's cost_price; update
products.unit_price; insert a row into product_price_history (old price, new price, reason);
and insert a row into audit_logs (table_name = 'products', action = 'UPDATE', old and new
price as JSONB). Then:

Show product 71's price and cost. CALL the procedure to set it to KES 1,099.00, reason
'Supplier price increase - Nov 2026'. Show the new price, the history row and the audit row.
CALL it with KES 500.00 and show it is rejected and that no extra history row was written.
Required concept. Stored procedure, FOR UPDATE, validation, writing to several tables.
Expected output. product_id, product_name, unit_price, cost_price (before/after);
price_history_id, product_id, old_price, new_price, change_reason; table_name, record_id, action, old_data, new_data.*/

CREATE OR REPLACE procedure sp_update_product_price(p_product_id INTEGER,p_new_price  NUMERIC, p_reason     VARCHAR)
language plpgsql
AS $$
DECLARE
    v_product_name VARCHAR;
    v_old_price    NUMERIC;
    v_cost_price   NUMERIC;
BEGIN
    SELECT product_name, unit_price, cost_price
    INTO v_product_name, v_old_price, v_cost_price
    FROM sokomart.products
    WHERE product_id = p_product_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % does not exist', p_product_id;
    END IF;

    IF p_new_price <= 0 THEN
        RAISE EXCEPTION 'Invalid price % for product %: must be greater than 0',
            p_new_price, p_product_id;
    END IF;
IF p_new_price < v_cost_price THEN
        RAISE EXCEPTION 'Invalid price % for product %: cannot be below cost_price (%)',
            p_new_price, p_product_id, v_cost_price;
    END IF;

    UPDATE sokomart.products
    SET unit_price = p_new_price
    WHERE product_id = p_product_id;

    INSERT INTO sokomart.product_price_history ( product_id,old_price, new_price,change_reason)
    VALUES (p_product_id,v_old_price,p_new_price,p_reason);

    INSERT INTO sokomart.audit_logs ( table_name, record_id, action,old_data,new_data )
    VALUES ('products',p_product_id::VARCHAR,
        'UPDATE',
        jsonb_build_object('unit_price', v_old_price),
        jsonb_build_object('unit_price', p_new_price)
    );
END;
$$;


SELECT
    product_id,
    product_name,
    unit_price,
    cost_price
FROM sokomart.products
WHERE product_id = 71;

CALL sokomart.sp_update_product_price(
    71,
    1099.00,
    'Supplier price increase - Nov 2026');



/*Question 19 — Trigger + procedure: order status changes are always logged (Hard)
Scenario. Disputes keep coming up about who changed an order's status and when.
Task.
(a) Write a trigger function and the trigger trg_orders_status_audit (AFTER INSERT OR UPDATE OF order_status ON sokomart.orders FOR EACH ROW). On insert it writes an order_status_history
row with old_status NULL; on an update that actually changes the status it writes the old and
new status. Both cases also write an audit_logs row.*/

create or replace function fn_orders_status_audit()
returns TRIGGER
language plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO sokomart.order_status_history (
            order_id,
            old_status,
            new_status
        )
        VALUES (
            NEW.order_id,
            NULL,
            NEW.order_status
        );

        INSERT INTO sokomart.audit_logs (
            table_name,
            record_id,
            action,
            old_data,
            new_data
        )
        VALUES (
            'orders',
            NEW.order_id,
            'INSERT',
            NULL,
            to_jsonb(NEW)
        );

        RETURN NEW;

    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.order_status IS DISTINCT FROM OLD.order_status THEN
            INSERT INTO sokomart.order_status_history (
                order_id,
                old_status,
                new_status
            )
            VALUES (
                NEW.order_id,
                OLD.order_status,
                NEW.order_status
            );

            INSERT INTO sokomart.audit_logs (
                table_name,
                record_id,
                action,
                old_data,
                new_data
            )
            VALUES (
                'orders',
                NEW.order_id,
                'UPDATE',
                to_jsonb(OLD),
                to_jsonb(NEW)
            );
        END IF;

        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_status_audit ON sokomart.orders;

CREATE TRIGGER trg_orders_status_audit
AFTER INSERT OR UPDATE OF order_status ON sokomart.orders
FOR EACH ROW
EXECUTE FUNCTION sokomart.fn_orders_status_audit();
--(b) Write sokomart.sp_update_order_status(p_order_id INTEGER, p_new_status VARCHAR) that allows
--only pending → completed, pending → cancelled and completed → returned, and raises an exception
--for anything else. When an order becomes completed its payment becomes successful; when it becomes
--cancelled an unpaid payment becomes failed.

CREATE OR REPLACE PROCEDURE sokomart.sp_update_order_status(
    p_order_id   INTEGER,
    p_new_status VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_current_status VARCHAR(12);
    v_allowed        BOOLEAN := FALSE;
BEGIN
    SELECT order_status
      INTO v_current_status
      FROM sokomart.orders
     WHERE order_id = p_order_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % does not exist', p_order_id;
    END IF;

    v_allowed := (
        (v_current_status = 'pending'   AND p_new_status IN ('completed', 'cancelled'))
        OR (v_current_status = 'completed' AND p_new_status = 'returned')
    );

    IF NOT v_allowed THEN
        RAISE EXCEPTION 'Invalid order status transition for order %: % -> %',
            p_order_id, v_current_status, p_new_status;
    END IF;

    UPDATE sokomart.orders
       SET order_status = p_new_status
     WHERE order_id = p_order_id;

    IF p_new_status = 'completed' THEN
        UPDATE sokomart.payments
           SET payment_status = 'successful'
         WHERE order_id = p_order_id;
    ELSIF p_new_status = 'cancelled' THEN
        UPDATE sokomart.payments
           SET payment_status = 'failed'
         WHERE order_id = p_order_id
           AND payment_status = 'pending';
    END IF;
END;
$$;
--(c) Prove it on order 48882 (pending): show order + payment status, CALL the procedure to
--complete it, show both again, the history row and the audit row. Then run a plain UPDATE setting it
--to returned and show that the trigger logged that too. Then run an UPDATE that sets
--shipping_county = shipping_county and show that no new history row appeared (still 2).
--Finally show the exception for CALL sokomart.sp_update_order_status(49961, 'completed') (a cancelled order).
--Required concept. Trigger function, TG_OP, OLD/NEW, IS DISTINCT FROM; procedure with rules.
--Expected output. order_id, order_status, payment_status; order_id, old_status, new_status;
--table_name, record_id, action, old_data, new_data; the error message.

-- 1. Before: order 48882 status + payment status
SELECT o.order_id, o.order_status, p.payment_status
FROM sokomart.orders o
LEFT JOIN sokomart.payments p ON p.order_id = o.order_id
WHERE o.order_id = 48882;

-- 2. Complete order 48882 via procedure
CALL sokomart.sp_update_order_status(48882, 'completed');

-- 3. After CALL: order + payment status
SELECT o.order_id, o.order_status, p.payment_status
FROM sokomart.orders o
LEFT JOIN sokomart.payments p ON p.order_id = o.order_id
WHERE o.order_id = 48882;

-- 4. History rows for 48882
SELECT order_id, old_status, new_status, changed_at
FROM sokomart.order_status_history
WHERE order_id = 48882
ORDER BY status_history_id;

-- 5. Audit log rows for 48882
SELECT table_name, record_id, action, old_data, new_data
FROM sokomart.audit_logs
WHERE table_name = 'orders' AND record_id = 48882
ORDER BY audit_id;

-- 6. Plain UPDATE to returned (trigger should log it)
UPDATE sokomart.orders
   SET order_status = 'returned'
 WHERE order_id = 48882;

SELECT order_id, old_status, new_status, changed_at
FROM sokomart.order_status_history
WHERE order_id = 48882
ORDER BY status_history_id;

-- 7. No-op UPDATE on shipping_county (history count should stay at 2)
UPDATE sokomart.orders
   SET shipping_county = shipping_county
 WHERE order_id = 48882;

SELECT COUNT(*) AS history_row_count
FROM sokomart.order_status_history
WHERE order_id = 48882;


/*Question 20 — Procedure: place an order atomically (Hard)
Scenario. The new checkout service will call one database procedure to place an order. Either the
whole order is saved — order, lines, payment, stock — or nothing is.
Task. Write
sokomart.sp_place_order(p_customer_id INTEGER, p_product_ids INTEGER[], p_quantities INTEGER[], p_payment_method VARCHAR, INOUT p_order_id INTEGER DEFAULT NULL). It must:

reject a customer who does not exist or is not active, and arrays of different lengths;
insert the order (pending, today, shipping_county = the customer's county);
for each product, decrease stock with a conditional UPDATE (… WHERE stock_quantity >= qty AND product_status = 'active'); if no row was updated, RAISE EXCEPTION with the product id, requested
and available quantity — this undoes everything done so far;
insert each order line at the product's current price, no discount;
set delivery_fee with the SokoMart rule (docs/data_dictionary.md: free from KES 5,000 of items;
otherwise Nairobi 200, Kiambu/Kajiado/Machakos 250, elsewhere 350) and total_amount;
insert a pending payment for the full amount (a transaction reference for every method except cash on delivery);
return the new order_id.
Then:*/

CREATE OR REPLACE PROCEDURE sokomart.sp_place_order(
    p_customer_id    INTEGER,
    p_product_ids    INTEGER[],
    p_quantities     INTEGER[],
    p_payment_method VARCHAR,
    INOUT p_order_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_county          VARCHAR(40);
    v_customer_status VARCHAR(12);
    v_len_products    INTEGER;
    v_len_quantities  INTEGER;
    v_idx             INTEGER;
    v_product_id      INTEGER;
    v_qty             INTEGER;
    v_unit_price      NUMERIC(12,2);
    v_stock_before    INTEGER;
    v_product_status  VARCHAR(15);
    v_line_total      NUMERIC(12,2);
    v_items_total     NUMERIC(12,2) := 0;
    v_delivery_fee    NUMERIC(12,2) := 0;
    v_total_amount    NUMERIC(12,2) := 0;
    v_tx_ref          VARCHAR(30);
BEGIN
   
    v_len_products   := COALESCE(array_length(p_product_ids, 1), 0);
    v_len_quantities := COALESCE(array_length(p_quantities, 1), 0);

    IF v_len_products = 0 OR v_len_products <> v_len_quantities THEN
        RAISE EXCEPTION 'p_product_ids and p_quantities must be non-empty arrays of equal length';
    END IF;

    
    SELECT county, customer_status
      INTO v_county, v_customer_status
      FROM sokomart.customers
     WHERE customer_id = p_customer_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer % does not exist', p_customer_id;
    END IF;

    IF v_customer_status <> 'active' THEN
        RAISE EXCEPTION 'Customer % is not active (status: %)', p_customer_id, v_customer_status;
    END IF;

    
    INSERT INTO sokomart.orders (
        customer_id,
        order_date,
        order_status,
        shipping_county,
        delivery_fee,
        total_amount )
    VALUES (
        p_customer_id,
        CURRENT_TIMESTAMP,
        'pending',
        v_county,
        0,
        0)
    RETURNING order_id INTO p_order_id;

   
    FOR v_idx IN 1..v_len_products LOOP
        v_product_id := p_product_ids[v_idx];
        v_qty        := p_quantities[v_idx];

        IF v_qty IS NULL OR v_qty <= 0 THEN
            RAISE EXCEPTION 'Invalid quantity % for product %', v_qty, v_product_id;
        END IF;

        SELECT unit_price, stock_quantity, product_status
          INTO v_unit_price, v_stock_before, v_product_status
          FROM sokomart.products
         WHERE product_id = v_product_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Product % does not exist', v_product_id;
        END IF;

        UPDATE sokomart.products
           SET stock_quantity = stock_quantity - v_qty
         WHERE product_id = v_product_id
           AND stock_quantity >= v_qty
           AND product_status = 'active';

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Insufficient stock or inactive product %: requested %, available % (status: %)',
                v_product_id, v_qty, v_stock_before, v_product_status;
        END IF;

        v_line_total  := ROUND(v_qty * v_unit_price, 2);
        v_items_total := v_items_total + v_line_total;

        INSERT INTO sokomart.order_items (
            order_id,
            product_id,
            quantity,
            unit_price,
            discount_percentage,
            line_total )
        VALUES (
            p_order_id,
            v_product_id,
            v_qty,
            v_unit_price,
            0,
            v_line_total);
    END LOOP;

    
    IF v_items_total >= 5000 THEN
        v_delivery_fee := 0;
    ELSIF v_county = 'Nairobi' THEN
        v_delivery_fee := 200;
    ELSIF v_county IN ('Kiambu', 'Kajiado', 'Machakos') THEN
        v_delivery_fee := 250;
    ELSE
        v_delivery_fee := 350;
    END IF;

    v_total_amount := v_items_total + v_delivery_fee;

    UPDATE sokomart.orders
       SET delivery_fee = v_delivery_fee,
           total_amount = v_total_amount
     WHERE order_id = p_order_id;

    
    IF p_payment_method = 'cash on delivery' THEN
        v_tx_ref := NULL;
    ELSE
        v_tx_ref := 'TXN-' || p_order_id || '-' || EXTRACT(EPOCH FROM clock_timestamp())::BIGINT;
    END IF;

    INSERT INTO sokomart.payments (
        order_id,
        payment_date,
        payment_method,
        amount,
        payment_status,
        transaction_reference)
    VALUES (
        p_order_id,
        CURRENT_TIMESTAMP,
        p_payment_method,
        v_total_amount,
        'pending',
        v_tx_ref );
END;
$$;


 
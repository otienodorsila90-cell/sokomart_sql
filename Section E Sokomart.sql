/*Section E — Optimisation and transactions
Question 21 — Read a query plan (Medium)
Scenario. The Kisumu dashboard query feels slow.
Task. Run EXPLAIN (ANALYZE, BUFFERS) on this query, then run the query itself:*/


SELECT c.customer_id, c.first_name, c.last_name, SUM(i.line_total) AS revenue
FROM customers c
JOIN orders o      ON o.customer_id = c.customer_id
JOIN order_items i ON i.order_id = o.order_id
WHERE c.county = 'Kisumu'
  AND o.order_status = 'completed'
  AND o.order_date >= '2026-09-01' AND o.order_date < '2026-10-01'
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY revenue DESC;
/*In your SQL file, under the plan, add a comment block filling in this table from your plan:
top_node | join_methods_used | scan_on_orders | scan_on_customers | estimated_vs_actual_rows_orders | planning_ms | execution_ms | result_rows.
Required concept. EXPLAIN ANALYZE, BUFFERS.
Expected output. The plan (screenshot) + the filled-in table + the query's row count.*/

--Question 22 — Prove the indexes help (Hard)
--Scenario. You must convince the team lead that 05_indexes.sql is worth deploying.
--Task.
--(a) Drop the indexes (the commented DROP INDEX block at the bottom of 05_indexes.sql) and run
--ANALYZE. Run EXPLAIN ANALYZE on: (1) SELECT order_id, order_date, total_amount FROM sokomart.orders WHERE customer_id = 408 ORDER BY order_date; (2) SELECT * FROM sokomart.payments WHERE order_id = 25000;
--(3) SELECT order_id, quantity, line_total FROM sokomart.order_items WHERE product_id = 71;


SELECT ROUND(AVG(unit_price), 2) AS avg_beauty_price_before
FROM sokomart.products
WHERE category = 'Beauty';

BEGIN;

UPDATE products
   SET unit_price = ROUND(unit_price * 0.90, 2)
 WHERE category = 'Beauty';


SELECT ROUND(AVG(unit_price), 2) AS avg_beauty_price_inside
FROM products
WHERE category = 'Beauty';

ROLLBACK;


SELECT ROUND(AVG(unit_price), 2) AS avg_beauty_price_after
FROM products
WHERE category = 'Beauty';

SELECT product_id, stock_quantity
FROM products
WHERE product_id IN (59, 166)
ORDER BY product_id;

BEGIN;


WITH old_p59 AS (
    SELECT to_jsonb(p) AS data
    FROM sokomart.products p
    WHERE product_id = 59
),
updated_p59 AS (
    UPDATE sokomart.products
       SET stock_quantity = stock_quantity + 40
     WHERE product_id = 59
    RETURNING product_id, to_jsonb(products.*) AS data)
INSERT INTO sokomart.audit_logs (table_name, record_id, action, old_data, new_data)
SELECT 'products', u.product_id, 'UPDATE', o.data, u.data
FROM updated_p59 u
CROSS JOIN old_p59 o;

SAVEPOINT after_restock;

--Question 23 — Transactions you can see (Medium)
--Scenario. The merchandising team wants to try out price and stock changes safely.
--Task.
--(a) Show the average Beauty price. BEGIN; cut every Beauty price by 10% (round to 2 dp); show the
--average inside the transaction; ROLLBACK; show it is back to the original.
SELECT
    ROUND(AVG(unit_price)::NUMERIC, 2) AS avg_beauty_price_before
FROM products
WHERE category = 'Beauty';


BEGIN;

UPDATE products
SET unit_price = ROUND((unit_price * 0.90)::NUMERIC, 2)
WHERE category = 'Beauty';

SELECT
    ROUND(AVG(unit_price)::NUMERIC, 2) AS avg_beauty_price_in_tx
FROM products
WHERE category = 'Beauty';

ROLLBACK;

SELECT
    ROUND(AVG(unit_price)::NUMERIC, 2) AS avg_beauty_price_after_rollback
FROM products
WHERE category = 'Beauty';


--(b) Show stock for products 59 and 166. BEGIN; add 40 units to product 59 and insert an
--audit_logs row recording the restock; SAVEPOINT after_restock; set product 166's stock to 0 by
--mistake; show both; ROLLBACK TO SAVEPOINT after_restock; COMMIT. Show that 59 kept its +40 and 166 is unchanged.
--(c) BEGIN; add 1 to product 166's stock; then try to set it to −5 (breaks chk_products_stock);
--COMMIT. Show the error, that COMMIT reported ROLLBACK, and that product 166's stock is unchanged.
--Required concept. BEGIN / COMMIT / ROLLBACK / SAVEPOINT / ROLLBACK TO SAVEPOINT, aborted transactions.
--Expected output. before/inside/after values for each part, and the error message in (c).
UPDATE sokomart.products
   SET stock_quantity = 0
 WHERE product_id = 166;


SELECT product_id, stock_quantity
FROM sokomart.products
WHERE product_id IN (59, 166)
ORDER BY product_id;

ROLLBACK TO SAVEPOINT after_restock;

COMMIT;


SELECT product_id, stock_quantity
FROM sokomart.products
WHERE product_id IN (59, 166)
ORDER BY product_id;

SELECT audit_id, table_name, record_id, action, old_data, new_data, changed_at
FROM sokomart.audit_logs
WHERE table_name = 'products' AND record_id = 59
ORDER BY audit_id DESC
LIMIT 1;

SELECT product_id, stock_quantity
FROM sokomart.products
WHERE product_id = 166;

BEGIN;

UPDATE sokomart.products
   SET stock_quantity = stock_quantity + 1
 WHERE product_id = 166;


UPDATE sokomart.products
   SET stock_quantity = -5
 WHERE product_id = 166;

ROLLBACK;

SELECT product_id, stock_quantity
FROM sokomart.products
WHERE product_id = 166;

BEGIN;

UPDATE sokomart.products
   SET stock_quantity = stock_quantity + 1
 WHERE product_id = 166;

-- Breaks chk_products_stock (stock_quantity >= 0)
UPDATE sokomart.products
   SET stock_quantity = -5
 WHERE product_id = 166;

COMMIT;



--Question 24 — Clean up the duplicate payments (Hard)
--Scenario. Some settlement files were sent twice (or three times), so payment_staging has
--duplicate rows. Finance must not double-count them.
--Task. A duplicate is a row with the same payment_id, order_id, payment_date, payment_method, amount, payment_status, transaction_reference as an earlier row. Keep the first-loaded copy (earliest
--loaded_at, then lowest staging_id).
--(a) Count the duplicated payments, the extra rows to delete and the most copies of one payment.

WITH ranked_payments AS (
    SELECT staging_id, payment_id,
    ROW_NUMBER() OVER (PARTITION by payment_id,                order_id,
                payment_date,payment_method,amount, payment_status,transaction_reference
            ORDER BY loaded_at ASC, staging_id ASC
        ) AS copy_no
    FROM payment_staging),
per_payment AS (
    SELECT
        payment_id, COUNT(*) AS total_copies,COUNT(*) FILTER (WHERE copy_no > 1) AS extra_copies
    FROM ranked_payments
    GROUP BY payment_id)
SELECT
    COUNT(*) FILTER (WHERE total_copies > 1) AS duplicated_payments,
    COALESCE(SUM(extra_copies), 0)           AS extra_rows_to_delete,
    COALESCE(MAX(total_copies), 0)           AS max_copies
FROM per_payment;

rollback;
--(b) List the first 10 rows that will be deleted, with their copy number (ROW_NUMBER()).


WITH top_ten AS (
    select *, ROW_NUMBER() OVER (PARTITION BY order_id, product_id ORDER BY order_item_id) AS copy_num
    FROM order_items)
SELECT *
FROM top_ten
WHERE copy_num > 1
ORDER BY order_item_id
LIMIT 10;


--(c) Show row count and distinct payment_id count. In a transaction: delete the extra rows using
--the ROW_NUMBER() CTE; check that rows = distinct payments and that the staged amount equals the sum of
--the same payments in sokomart.payments; then COMMIT.

SELECT
    COUNT(*) AS staging_rows_before,
    COUNT(DISTINCT payment_id)  AS distinct_payments_before
FROM payment_staging;

BEGIN;

WITH ranked_payments AS (
    SELECT
        staging_id,
        ROW_NUMBER() OVER (
            PARTITION by payment_id, order_id,payment_date, payment_method,amount,payment_status,transaction_reference
            ORDER BY loaded_at ASC, staging_id ASC ) AS copy_no
    FROM payment_staging),
dupes AS (select staging_id
    FROM ranked_payments
    WHERE copy_no > 1)
DELETE FROM payment_staging ps
USING dupes d
WHERE ps.staging_id = d.staging_id;


WITH staging_summary AS (
    SELECT
        COUNT(*) AS staging_rows_after,
        COUNT(DISTINCT payment_id)  AS distinct_payments_after,
        COALESCE(SUM(amount), 0) AS staged_amount_after
    FROM payment_staging),
payments_summary AS (
    SELECT
        COALESCE(SUM(p.amount), 0)  AS same_payments_in_payments_table
    FROM payments p
    WHERE p.payment_id IN (SELECT DISTINCT payment_id FROM sokomart.payment_staging))
SELECT
    s.staging_rows_after,s.distinct_payments_after,s.staged_amount_after, p.same_payments_in_payments_table
FROM staging_summary s
CROSS JOIN payments_summary p;

COMMIT;


--(d) Add a unique index on payment_staging(payment_id) and show that re-inserting a payment now fails.
--Touch only payment_staging.

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_staging_payment_id
    ON payment_staging (payment_id);

INSERT INTO payment_staging (
payment_id,order_id,payment_date,payment_method,amount, payment_status,transaction_reference, source_file)
select payment_id,order_id,payment_date,payment_method,amount, payment_status,transaction_reference,'replay_test.csv'
FROM payment_staging
ORDER BY staging_id
LIMIT 1;

rollback;

/*Question 25 — Three months in a row (Hard)
Scenario. Retention wants customers who bought (completed orders) in at least 3 consecutive
calendar months — the habit the subscription offer is aimed at.
Task. Build distinct customer-months in a CTE, find runs of consecutive months (gaps-and-islands:
month − ROW_NUMBER() months is constant along a run, or use LAG), and for each qualifying customer
return their longest run (earliest one if tied). Show the top 10 by streak_length (then customer_id),
and a second query with the number of qualifying customers and the longest streak in the data.
Required concept. Chained CTEs + window functions (gaps and islands).
Expected output. customer_id, full_name, county, streak_start_month, streak_end_month, streak_length;
then customers_with_3plus_streak, longest_streak.*/

WITH customer_months AS (
    SELECT distinct o.customer_id, DATE_TRUNC('month', o.order_date)::DATE AS order_month
    FROM orders o
    WHERE o.order_status = 'completed'),
numbered_months AS (
    SELECT
        customer_id,order_month,
        (order_month - (ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_month) * INTERVAL '1 month'))::DATE AS island_key
    FROM customer_months),
streaks AS (
    SELECT
        customer_id,
        MIN(order_month) as streak_start_month,
        MAX(order_month) AS streak_end_month,
        COUNT(*)::INTEGER as streak_length
    FROM numbered_months
    GROUP BY customer_id, island_key
    HAVING COUNT(*) >= 3),
best_streaks AS (
    SELECT
        s.customer_id, s.streak_start_month,s.streak_end_month,s.streak_length,
        ROW_NUMBER() OVER (
            PARTITION BY s.customer_id
            ORDER BY s.streak_length DESC, s.streak_start_month ASC ) AS rn
    FROM streaks s)
SELECT
    bs.customer_id,c.first_name || ' ' || c.last_name AS full_name,c.county,TO_CHAR(bs.streak_start_month, 'YYYY-MM') AS streak_start_month,TO_CHAR(bs.streak_end_month, 'YYYY-MM')   AS streak_end_month,
    bs.streak_length
FROM best_streaks bs
JOIN customers c ON c.customer_id = bs.customer_id
WHERE bs.rn = 1
ORDER BY bs.streak_length DESC, bs.customer_id ASC
LIMIT 10;



CREATE SCHEMA amazon_brazil;

SET search_path TO amazon_brazil;

-- creating tables

CREATE TABLE amazon_brazil.customers (
    customer_id VARCHAR PRIMARY KEY,
    customer_unique_id VARCHAR,
    customer_zip_code_prefix INTEGER
);
CREATE TABLE amazon_brazil.orders (
    order_id VARCHAR PRIMARY KEY,
    customer_id VARCHAR REFERENCES amazon_brazil.customers(customer_id),
    order_status VARCHAR,
    order_purchase_timestamp TIMESTAMP,
    order_approved_at TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);
CREATE TABLE amazon_brazil.seller (
    seller_id VARCHAR PRIMARY KEY,
    seller_zip_code_prefix INTEGER,
    seller_city VARCHAR,
    seller_state VARCHAR
);
CREATE TABLE amazon_brazil.product (
    product_id VARCHAR PRIMARY KEY,
    product_category_name VARCHAR,
    product_name_length INTEGER,
    product_description_length INTEGER,
    product_photos_qty INTEGER,
    product_weight_g INTEGER,
    product_length_cm INTEGER,
    product_height_cm INTEGER,
    product_width_cm INTEGER
);
CREATE TABLE amazon_brazil.payments (
    order_id VARCHAR REFERENCES amazon_brazil.orders(order_id),
    payment_sequential INTEGER,
    payment_type VARCHAR,
    payment_installments INTEGER,
    payment_value NUMERIC(10,2)
);
CREATE TABLE amazon_brazil.order_items (
    order_id VARCHAR REFERENCES amazon_brazil.orders(order_id),
    order_item_id INTEGER,
    product_id VARCHAR REFERENCES amazon_brazil.product(product_id),
    seller_id VARCHAR REFERENCES amazon_brazil.seller(seller_id),
    shipping_limit_date TIMESTAMP,
    price NUMERIC(10,2),
    freight_value NUMERIC(10,2)
);

--Analysis - I

-- Q1: Average payment value rounded to integer
SET search_path TO amazon_brazil;
SELECT 
    payment_type,
    ROUND(AVG(payment_value)) AS rounded_avg_payment
FROM payments
GROUP BY payment_type
ORDER BY rounded_avg_payment ASC;

-- Q2: Percentage distribution of orders by payment type

SELECT 
    payment_type,
    ROUND(
        COUNT(DISTINCT order_id) * 100.0 /
        (SELECT COUNT(DISTINCT order_id) FROM payments),
        1
    ) AS percentage_orders
FROM payments
GROUP BY payment_type
ORDER BY percentage_orders DESC;

-- Q3: Products priced between 100 and 500 containing 'Smart'

select distinct
p.product_id,oi.price 
from product p 
join order_items oi 
on p.product_id=oi.product_id
where oi.price between 100 and 500
and p.product_category_name like '%smart%'
order by oi.price desc

-- Q4: top 3 months with the highest total sales value, rounded to the nearest integer.

SELECT 
    DATE_TRUNC('month', o.order_purchase_timestamp) AS month,
    ROUND(SUM(p.payment_value)) AS total_sales
FROM orders o
JOIN payments p 
    ON o.order_id = p.order_id
GROUP BY month
ORDER BY total_sales DESC
LIMIT 3;

--Q5: Categories with price difference > 500
select p.product_category_name,
max(oi.price)-min(oi.price) as price_difference 
from product p 
join order_items oi 
on p.product_id=oi.product_id 
group by product_category_name 
having max(oi.price)-min(oi.price)>500

--Q6 Payment types with least standard deviation
select payment_type,
STDDEV(payment_value) as std_deviation 
from payments
group by payment_type
order by std_deviation asc

--Q7 Products with missing or single-character category
select product_id, product_category_name 
from product
where product_category_name is null
or length(product_category_name)=1

set search_path to amazon_brazil

-- Analysis 2 
-- Q1: Payment type distribution by order value segment

WITH order_totals AS (
    SELECT 
        order_id,
        SUM(payment_value) AS total_order_value
    FROM amazon_brazil.payments
    GROUP BY order_id
)

SELECT 
    CASE 
        WHEN ot.total_order_value < 200 THEN 'Low'
        WHEN ot.total_order_value BETWEEN 200 AND 1000 THEN 'Medium'
        ELSE 'High'
    END AS order_value_segment,
    p.payment_type,
    COUNT(*) AS total_count
FROM order_totals ot
JOIN amazon_brazil.payments p 
    ON ot.order_id = p.order_id
GROUP BY order_value_segment, p.payment_type
ORDER BY total_count DESC;

--Q2  Price statistics per category
select p.product_category_name, 
min(ot.price) as min_price, 
max(ot.price) as max_pricew, 
round(avg(ot.price),2) as avg_price
from product p 
join order_items ot
on p.product_id=ot.product_id
group by p.product_category_name
order by avg_price desc

--Q3 customer with multiple orders
select c.customer_unique_id, count(o.order_id) as total_orders
from customers c
join orders o
on c.customer_id=o.customer_id
group by customer_unique_id
having count(o.order_id) > 1


--Q4 
WITH customer_order_counts AS (
    SELECT 
        c.customer_unique_id,
        COUNT(o.order_id) AS total_orders
    FROM amazon_brazil.customers c
    JOIN amazon_brazil.orders o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
),
customer_types AS (
    SELECT 
        customer_unique_id,
        total_orders,
        CASE 
            WHEN total_orders = 1 THEN 'New'
            WHEN total_orders BETWEEN 2 AND 4 THEN 'Returning'
            ELSE 'Loyal'
        END AS customer_type
    FROM customer_order_counts
)
SELECT 
    customer_unique_id,
    customer_type
FROM customer_types
ORDER BY customer_unique_id;


set search_path to amazon_brazil

--Q5 Top 5 categories by revenue
select p.product_category_name,
sum(oi.price) as total_revenue
from product p 
join order_items oi
on p.product_id=oi.product_id
group by product_category_name 
order by total_revenue desc
limit 5;

--Analysis 3
--Q1 Compare total sales between seasons
SELECT 
    season,
    SUM(total_price) AS total_sales
FROM (
    SELECT 
        oi.price AS total_price,
        CASE 
            WHEN EXTRACT(MONTH FROM o.order_purchase_timestamp) IN (3,4,5) THEN 'Spring'
            WHEN EXTRACT(MONTH FROM o.order_purchase_timestamp) IN (6,7,8) THEN 'Summer'
            WHEN EXTRACT(MONTH FROM o.order_purchase_timestamp) IN (9,10,11) THEN 'Autumn'
            ELSE 'Winter'
        END AS season
    FROM amazon_brazil.order_items oi
    JOIN amazon_brazil.orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
) seasonal_sales
GROUP BY season
ORDER BY total_sales DESC;

--Q2 Identify products that have total quantity sold above the overall average quantity
SELECT 
    product_id,
    COUNT(order_id) AS total_quantity_sold
FROM amazon_brazil.order_items
GROUP BY product_id
HAVING COUNT(order_id) > (
    SELECT 
        AVG(product_count)
    FROM (
        SELECT 
            COUNT(order_id) AS product_count
        FROM amazon_brazil.order_items
        GROUP BY product_id
    ) avg_table
)
ORDER BY total_quantity_sold DESC;

--Q3 Calculate total monthly revenue for 2018
SELECT 
    TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM') AS month,
    SUM(oi.price) AS total_revenue
FROM amazon_brazil.order_items oi
JOIN amazon_brazil.orders o
    ON oi.order_id = o.order_id
WHERE 
    o.order_status = 'delivered'
    AND EXTRACT(YEAR FROM o.order_purchase_timestamp) = 2018
GROUP BY month
ORDER BY month;

--Q4 Segment customers by purchase frequency
WITH customer_order_counts AS (
    SELECT 
        c.customer_unique_id,
        COUNT(o.order_id) AS total_orders
    FROM amazon_brazil.customers c
    JOIN amazon_brazil.orders o
        ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
customer_segments AS (
    SELECT 
        customer_unique_id,
        CASE 
            WHEN total_orders BETWEEN 1 AND 2 THEN 'Occasional'
            WHEN total_orders BETWEEN 3 AND 5 THEN 'Regular'
            ELSE 'Loyal'
        END AS customer_type
    FROM customer_order_counts
)
SELECT 
    customer_type,
    COUNT(*) AS count
FROM customer_segments
GROUP BY customer_type
ORDER BY count DESC;

--Q5 Rank customers based on average order value
WITH order_totals AS (
    SELECT 
        o.order_id,
        o.customer_id,
        SUM(oi.price) AS order_value
    FROM amazon_brazil.orders o
    JOIN amazon_brazil.order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY o.order_id, o.customer_id
),

customer_avg AS (
    SELECT 
        customer_id,
        AVG(order_value) AS avg_order_value
    FROM order_totals
    GROUP BY customer_id
)
SELECT 
    customer_id,
    avg_order_value,
    RANK() OVER (ORDER BY avg_order_value DESC) AS customer_rank
FROM customer_avg
ORDER BY customer_rank
LIMIT 20;

--Q6 Calculate monthly cumulative sales for each product
WITH monthly_sales AS (
    SELECT 
        oi.product_id,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS sale_month,
        SUM(oi.price) AS monthly_sales
    FROM amazon_brazil.order_items oi
    JOIN amazon_brazil.orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.product_id, sale_month
)

SELECT 
    product_id,
    sale_month,
    SUM(monthly_sales) 
        OVER (PARTITION BY product_id ORDER BY sale_month) 
        AS total_sales
FROM monthly_sales
ORDER BY product_id, sale_month;

--Q7 Calculate total monthly sales per payment type for 2018
WITH monthly_sales AS (
    SELECT 
        p.payment_type,
        DATE_TRUNC('month', o.order_purchase_timestamp) AS sale_month,
        SUM(oi.price) AS monthly_total
    FROM amazon_brazil.orders o
    JOIN amazon_brazil.order_items oi
        ON o.order_id = oi.order_id
    JOIN amazon_brazil.payments p
        ON o.order_id = p.order_id
    WHERE 
        o.order_status = 'delivered'
        AND EXTRACT(YEAR FROM o.order_purchase_timestamp) = 2018
    GROUP BY p.payment_type, sale_month
)

SELECT 
    payment_type,
    sale_month,
    monthly_total,
    ROUND(
        (monthly_total - LAG(monthly_total) 
            OVER (PARTITION BY payment_type ORDER BY sale_month)
        )
        /
        LAG(monthly_total) 
            OVER (PARTITION BY payment_type ORDER BY sale_month)
        * 100,
    2) AS monthly_change
FROM monthly_sales
ORDER BY payment_type, sale_month;

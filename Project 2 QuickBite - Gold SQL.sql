/* =====================================================================
   PROJECT 2: QuickBite Express - Crisis Recovery (Codebasics RPC 18)
   Tool: Microsoft Fabric  |  Author: Inchara Nagaraj
   Layers: lh_bronze (raw) -> lh_silver (clean, Dataflow Gen2) -> wh_gold (SQL views)
   All views live in wh_gold.dbo and read from lh_silver.dbo
   Phase = 'Pre-crisis' (Jan-May 2025) or 'Crisis' (Jun-Sep 2025)
   ===================================================================== */


/* ---------------------------------------------------------------------
   Row-count check (bronze and silver)
   Bronze: 8 tables match the CSVs. Silver: same, except fact_ratings
   68,842 -> 68,825 (17 blank rows removed)
   --------------------------------------------------------------------- */
SELECT 'dim_customer' AS table_name, COUNT(*) AS row_count FROM dim_customer
UNION ALL SELECT 'dim_restaurant', COUNT(*) FROM dim_restaurant
UNION ALL SELECT 'dim_delivery_partner_', COUNT(*) FROM dim_delivery_partner_
UNION ALL SELECT 'dim_menu_item', COUNT(*) FROM dim_menu_item
UNION ALL SELECT 'fact_orders', COUNT(*) FROM fact_orders
UNION ALL SELECT 'fact_order_items', COUNT(*) FROM fact_order_items
UNION ALL SELECT 'fact_ratings', COUNT(*) FROM fact_ratings
UNION ALL SELECT 'fact_delivery_performance', COUNT(*) FROM fact_delivery_performance;


/* ---------------------------------------------------------------------
   Q1: How many orders were placed each month, Pre-crisis vs Crisis?
   View: gold_q1_monthly_orders
   Insight: about 22,760 orders/month before -> about 8,840 during (-61%),
            sudden drop in June, no recovery through September
   --------------------------------------------------------------------- */
SELECT
    YEAR(order_timestamp)  AS order_year,
    MONTH(order_timestamp) AS order_month,
    Phase,
    COUNT(*) AS total_orders
FROM lh_silver.dbo.fact_orders
GROUP BY YEAR(order_timestamp), MONTH(order_timestamp), Phase;
-- (ORDER BY order_year, order_month used only when exploring; views cannot have ORDER BY)


/* ---------------------------------------------------------------------
   Q2: Which top 5 cities had the biggest % drop in orders during the crisis?
   View: gold_q2_top5_city_decline
   Insight: Chennai -69.98%, Kolkata -69.19%, Bengaluru -69.17%,
            Hyderabad -68.92%, Ahmedabad -68.83%. All 8 cities fell 68-70%.
   --------------------------------------------------------------------- */
WITH city_orders AS (
    SELECT
        R.city,
        SUM(CASE WHEN O.Phase = 'Pre-crisis' THEN 1 ELSE 0 END) AS pre_crisis_orders,
        SUM(CASE WHEN O.Phase = 'Crisis' THEN 1 ELSE 0 END) AS crisis_orders
    FROM lh_silver.dbo.fact_orders O
    INNER JOIN lh_silver.dbo.dim_restaurant R
        ON O.restaurant_id = R.restaurant_id
    GROUP BY R.city
)
SELECT TOP 5
    city,
    pre_crisis_orders,
    crisis_orders,
    ROUND((crisis_orders - pre_crisis_orders) * 100.0 / pre_crisis_orders, 2) AS pct_change
FROM city_orders
ORDER BY pct_change ASC;


/* ---------------------------------------------------------------------
   Q3: Among restaurants with at least 50 pre-crisis orders, which top 10
       had the largest % decline during the crisis?
   Note: no single outlet (restaurant_id) has 50+ orders (max 21), so
         restaurants are grouped by restaurant_name (brands): 173 qualify.
   View: gold_q3_top10_restaurant_decline
   Insight: Royal Curry Mahal -94%, Taste of Cafe Corner -92% ...
            busy brands fell 83-94% vs about 69% overall
   --------------------------------------------------------------------- */
WITH restaurant_orders AS (
    SELECT R.restaurant_name,
           SUM(CASE WHEN Phase = 'Pre-crisis' THEN 1 ELSE 0 END) AS Pre_Crisis,
           SUM(CASE WHEN Phase = 'Crisis' THEN 1 ELSE 0 END) AS Crisis
    FROM lh_silver.dbo.dim_restaurant R
    INNER JOIN lh_silver.dbo.fact_orders O
        ON R.restaurant_id = O.restaurant_id
    GROUP BY R.restaurant_name
)
SELECT TOP 10 restaurant_name, Pre_Crisis, Crisis,
       ROUND((Crisis - Pre_Crisis) * 100.0 / Pre_Crisis, 2) AS pct_chg
FROM restaurant_orders
WHERE Pre_Crisis >= 50
ORDER BY pct_chg;


/* ---------------------------------------------------------------------
   Q4: What is the cancellation rate before vs during the crisis,
       and which cities are most affected?
   View: gold_q4_cancellation_by_city
   Insight: overall 6.06% -> 11.93% (doubled). Worst crisis city:
            Ahmedabad 13.03%, then Mumbai 12.35%, Chennai 12.19%
   --------------------------------------------------------------------- */
-- Part A (by phase, explored only)
SELECT Phase,
       SUM(CASE WHEN is_cancelled = 'Y' THEN 1 ELSE 0 END) AS Cancelled,
       COUNT(*) AS Order_Count,
       ROUND(SUM(CASE WHEN is_cancelled = 'Y' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS Cancel_Rate
FROM lh_silver.dbo.fact_orders
GROUP BY Phase;

-- Part B (saved as the view): one row per city, both rates side by side
SELECT R.city,
    CAST(ROUND(SUM(CASE WHEN O.Phase = 'Pre-crisis' AND O.is_cancelled = 'Y' THEN 1 ELSE 0 END) * 100.0
        / SUM(CASE WHEN O.Phase = 'Pre-crisis' THEN 1 ELSE 0 END), 2) AS DECIMAL(5,2)) AS Pre_Cancel_Rate,
    CAST(ROUND(SUM(CASE WHEN O.Phase = 'Crisis' AND O.is_cancelled = 'Y' THEN 1 ELSE 0 END) * 100.0
        / SUM(CASE WHEN O.Phase = 'Crisis' THEN 1 ELSE 0 END), 2) AS DECIMAL(5,2)) AS Crisis_Cancel_Rate
FROM lh_silver.dbo.fact_orders O
INNER JOIN lh_silver.dbo.dim_restaurant R
    ON R.restaurant_id = O.restaurant_id
GROUP BY R.city;


/* ---------------------------------------------------------------------
   Q5: What was the average delivery time in each phase, and did SLA
       compliance get worse during the crisis?
   (SLA_Met = 'Y' when actual_delivery_time_mins <= expected_delivery_time_mins,
    a conditional column built in the silver dataflow)
   View: gold_q5_delivery_sla
   Insight: 39.52 -> 60.12 minutes (+52%); on-time 43.6% -> 12.2%.
            SLA was already weak before the crisis.
   --------------------------------------------------------------------- */
SELECT CAST(AVG(actual_delivery_time_mins * 1.0) AS DECIMAL(5,2)) AS avg_delivery_time,
       CAST(SUM(CASE WHEN SLA_Met = 'Y' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS SLA_PCT,
       Phase
FROM lh_silver.dbo.fact_orders
GROUP BY Phase;


/* ---------------------------------------------------------------------
   Q6: Track the average customer rating month by month.
       Which months saw the sharpest drop?
   View: gold_q6_monthly_rating   (window function: LAG)
   Insight: 4.3-4.7 Jan-May; June 2.63 (sharpest drop, -1.86);
            September lowest at 2.31
   --------------------------------------------------------------------- */
WITH monthly AS (
    SELECT MONTH(review_timestamp) AS rating_month,
           AVG(rating) AS avg_rating
    FROM lh_silver.dbo.fact_ratings
    GROUP BY MONTH(review_timestamp)
)
SELECT rating_month,
       CAST(avg_rating AS DECIMAL(5,2)) AS avg_rating,
       CAST(avg_rating - LAG(avg_rating) OVER (ORDER BY rating_month) AS DECIMAL(5,2)) AS change_from_prev_month
FROM monthly;


/* ---------------------------------------------------------------------
   Q7: Most frequent negative keywords in crisis-period reviews
   -> answered in Power BI with a Word Cloud visual (dashboard page 4)
   --------------------------------------------------------------------- */


/* ---------------------------------------------------------------------
   Q8: Estimate the revenue loss, pre-crisis vs crisis
       (revenue = subtotal - discount + delivery fee)
   View: gold_q8_revenue_by_phase
   Insight: 7.52M/month -> 2.74M/month (-64%); about 4.79M lost per month,
            about 19.2M over the 4 crisis months.
            Compared per month because the phases have 5 vs 4 months.
   --------------------------------------------------------------------- */
WITH phase_revenue AS (
    SELECT Phase,
           SUM(subtotal_amount - discount_amount + delivery_fee) AS total_revenue,
           COUNT(DISTINCT MONTH(order_timestamp)) AS months
    FROM lh_silver.dbo.fact_orders
    GROUP BY Phase
)
SELECT Phase,
       CAST(total_revenue AS DECIMAL(12,2)) AS total_revenue,
       CAST(total_revenue / months AS DECIMAL(12,2)) AS avg_monthly_revenue
FROM phase_revenue;


/* ---------------------------------------------------------------------
   Q9: Among customers with 5+ pre-crisis orders, how many stopped
       ordering during the crisis, and how many of those had an average
       rating above 4.5?
   View: gold_q9_loyalty_impact   (two CTEs + LEFT JOIN)
   Insight: 58 loyal -> 49 stopped (84%) -> 26 rated above 4.5.
            Happy customers left: a trust problem, not a quality problem.
   --------------------------------------------------------------------- */
WITH customer_orders AS (
    SELECT customer_id,
           SUM(CASE WHEN Phase = 'Pre-crisis' THEN 1 ELSE 0 END) AS Pre_Crisis_Orders,
           SUM(CASE WHEN Phase = 'Crisis' THEN 1 ELSE 0 END) AS Crisis_Orders
    FROM lh_silver.dbo.fact_orders
    GROUP BY customer_id
),
customer_ratings AS (
    SELECT customer_id, AVG(rating) AS avg_rating
    FROM lh_silver.dbo.fact_ratings
    GROUP BY customer_id
)
SELECT COUNT(*) AS loyal_customers,
       SUM(CASE WHEN O.Crisis_Orders = 0 THEN 1 ELSE 0 END) AS stopped_ordering,
       SUM(CASE WHEN O.Crisis_Orders = 0 AND R.avg_rating > 4.5 THEN 1 ELSE 0 END) AS stopped_happy
FROM customer_orders O
LEFT JOIN customer_ratings R
    ON O.customer_id = R.customer_id
WHERE O.Pre_Crisis_Orders >= 5;


/* ---------------------------------------------------------------------
   Q10: Which high-value customers (top 5% by pre-crisis spend) showed the
        largest drop in orders and ratings during the crisis?
   View: gold_q10_vip_customers   (window function: NTILE(20), group 1 = top 5%)
   Insight: 4,342 VIPs; orders 11,822 -> 762 (-94%); 3,648 (84%) stopped;
            their avg rating 4.50 -> 2.52. Patterns explored in Power BI.
   --------------------------------------------------------------------- */
WITH customer_spend AS (
    SELECT customer_id,
           CAST(SUM(CASE WHEN Phase = 'Pre-crisis'
                         THEN subtotal_amount - discount_amount + delivery_fee
                         ELSE 0 END) AS DECIMAL(12,2)) AS pre_spend,
           SUM(CASE WHEN Phase = 'Pre-crisis' THEN 1 ELSE 0 END) AS Pre_Crisis_Orders,
           SUM(CASE WHEN Phase = 'Crisis' THEN 1 ELSE 0 END) AS Crisis_Orders
    FROM lh_silver.dbo.fact_orders
    GROUP BY customer_id
),
ranked AS (
    SELECT *,
           NTILE(20) OVER (ORDER BY pre_spend DESC) AS spend_group
    FROM customer_spend
    WHERE Pre_Crisis_Orders > 0
)
SELECT customer_id, pre_spend, Pre_Crisis_Orders, Crisis_Orders
FROM ranked
WHERE spend_group = 1;

-- Q10 Part B (explored only): VIP ratings before vs during the crisis
-- (same two CTEs as above, then:)
-- SELECT O.Phase, CAST(AVG(F.rating) AS DECIMAL(5,2)) AS avg_rating, COUNT(*) AS num_ratings
-- FROM ranked R
-- INNER JOIN lh_silver.dbo.fact_ratings F ON R.customer_id = F.customer_id
-- INNER JOIN lh_silver.dbo.fact_orders O ON F.order_id = O.order_id
-- WHERE R.spend_group = 1
-- GROUP BY O.Phase;


/* ---------------------------------------------------------------------
   SQL skills used: GROUP BY, JOIN (INNER and LEFT), SUM(CASE WHEN ...),
   CTEs (single and multiple), window functions (LAG, NTILE), CAST/ROUND,
   DECIMAL(p,s), COUNT(DISTINCT ...), TOP + ORDER BY, views
   Lessons: Fabric SQL is case-sensitive ('Pre-crisis', city);
            multiply by 100.0 / 1.0 to avoid integer division;
            views cannot use ORDER BY (unless with TOP)
   --------------------------------------------------------------------- */

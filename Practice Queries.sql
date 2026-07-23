/* =========================================================================
   FINANCE & FINTECH KPI PRACTICE - NORTHWIND POSTGRESQL
   ========================================================================= */


/* -------------------------------------------------------------------------
   SCENARIO 1: Cohort Analysis & Customer Retention
   Context: In fintech, acquiring a user is expensive; keeping them is where
            the profit lies. We need to understand if our customers are 
            sticking around after their first purchase.
            
   Problem: Create a monthly retention cohort analysis. Group our customers by
            their "activation month" (the month of their very first order). For
            each cohort, calculate the total number of new customers, and then
            calculate the percentage of those customers who placed another order
            in Month 1, Month 2, and Month 3 after their initial activation.
   ------------------------------------------------------------------------- */
with activiation as (
select customer_id ,
date_trunc('month',min(order_date)) :: date as ac_month
from orders
group by 1),

cohort as (
select a.ac_month,
       (extract(year from o.order_date)-extract(year from a.ac_month))*12 +
       extract(month from o.order_date)-extract(month from a.ac_month) as Moffset,
       o.customer_id 
from activiation a left join orders o
on a.customer_id=o.customer_id),
retain as (
select ac_month,Moffset,count(customer_id) as retention
from cohort 
group by 1,2
order by ac_month)

select ac_month,Moffset,retention,
round((retention:: numeric/ first_value(retention) over(partition by ac_month order by ac_month))*100,2)
from retain
where Moffset<4
order by 1,2;


/* -------------------------------------------------------------------------
   SCENARIO 2: RFM Segmentation
   Calculate the Recency (days since last order from the maximum date in the 
   database), Frequency (count of total orders), and Monetary Value (total net 
   revenue generated) for every customer. Using PostgreSQL window functions 
   (like NTILE), assign a score from 1 to 4 for each of the three metrics 
   (4 being the best). Finally, identify the "Champions" (customers scoring 4 
   across all three categories) and "At-Risk High-Value" customers (Monetary = 4, 
   but Recency = 1).
   ------------------------------------------------------------------------- */
with rfm as 
(
select 
      customer_id,
      (select MAX(order_date) from orders o ) - max(order_date) as Recency,
      count(distinct o.order_id) as Frequency,
      round(sum((od.quantity * od.unit_price)*(1-od.discount ))::decimal,2) as Monetary
      
from orders o left join order_details od
on o.order_id =od.order_id 
group by 1
),
rfm_segmentation as
(
select 
      *,
      ntile(4) over (order by Monetary) as Mone_tile,
      ntile(4) over (order by Frequency) as Freq_tile,
      ntile(4) over (order by Recency desc) as Recen_tile
from rfm
)

select 
customer_id,
recency,
Frequency,
Monetary,
case 
	when Mone_tile=4 and Freq_tile=4 and Recen_tile=4 then 'Champions'
	when Mone_tile=4 and Recen_tile=1 then 'At-Risk High-Value'
	else 'Average'
end as Tier

from
rfm_segmentation

/* -------------------------------------------------------------------------
   SCENARIO 3: ARPU and MoM Growth
   Calculate the Total Net Revenue, the count of Active Customers (customers 
   who placed at least one order that month), and the ARPU (Average Revenue 
   Per User) for each month in the year 1997. Add a column that calculates 
   the Month-over-Month (MoM) percentage growth rate of the Total Net Revenue.
   ------------------------------------------------------------------------- */

with month_group as (select date_trunc('month',o.order_date )::date as month,
       count(distinct o.customer_id) as "Customers#",
       round(sum((od.quantity * od.unit_price)*(1-od.discount ))::decimal,2) as revenue
from orders o left join order_details od 
on o.order_id = od.order_id 
where extract(year from o.order_date )= 1997
group by 1)

select *,
      Coalesce (round((revenue-lag(revenue) over(order by month)) / lag(revenue) over(order by month)*100,2),100) as "MoM Growth",
      round(revenue/"Customers#",2) as "Average Revenue Per User"
from month_group



/* -------------------------------------------------------------------------
   SCENARIO 4: The Cost of Discounting (Margin Erosion)
   Calculate the "Lost Revenue" (which we will consider our promotional cost) 
   due to discounts applied across all orders. Break this down by category_name. 
   Which product category is bleeding the most potential revenue due to discounts? 
   Additionally, calculate the effective discount rate (Total Discount Amount / 
   Total Gross Amount) for each category.
   ------------------------------------------------------------------------- */

select c.category_name,round(sum(od.quantity *od.unit_price * od.discount):: decimal,2) as "Lost Revenue"
from categories c left join products p 
on c.category_id = p.category_id 
left join order_details od
on p.product_id =od.product_id 
group by 1
order by 2 desc 
limit 1;

select
      c.category_name,
      concat( round(
            sum(od.quantity *od.unit_price * od.discount):: decimal
            / 
            sum(od.quantity *od.unit_price)::decimal *100,2),'%') as "effective discount rate"
from categories c left join products p 
on c.category_id = p.category_id 
left join order_details od
on p.product_id =od.product_id 
group by 1
order by 2 desc ;




/* -------------------------------------------------------------------------
   SCENARIO 5: Churn Rate and Lost Lifetime Value (LTV)
   Let's define a "Churned" customer as one who has not placed an order in 
   the final 6 months of our dataset's timeline. 
   1. Calculate our overall customer churn rate (Churned / Total). 
   2. Calculate the historical Customer Lifetime Value (CLV - total net 
      revenue generated over their entire history) for all customers. 
   3. Sum up the total CLV specifically of the churned customers. How much 
      historical value has walked out the door?
   ------------------------------------------------------------------------- */
WITH customer_metrics AS (
    SELECT 
        c.customer_id,
        COALESCE(SUM(od.unit_price * od.quantity * (1 - od.discount)), 0) AS clv,    
        CASE 
            WHEN MAX(o.order_date) <= (SELECT MAX(order_date) FROM orders) - INTERVAL '6 months' THEN 1 
            WHEN MAX(o.order_date) IS NULL THEN 1 
            ELSE 0 
        END AS is_churned
    FROM customers c 
    LEFT JOIN orders o ON c.customer_id = o.customer_id 
    LEFT JOIN order_details od ON o.order_id = od.order_id 
    GROUP BY c.customer_id
)

SELECT 
    ROUND((SUM(is_churned)::numeric / COUNT(*)) * 100, 2) AS churn_rate_percentage,
    ROUND(SUM(clv)::numeric, 2) AS total_historical_clv,
    ROUND(SUM(CASE WHEN is_churned = 1 THEN clv ELSE 0 END)::numeric, 2) AS total_lost_clv
FROM customer_metrics;
     
     
/* -------------------------------------------------------------------------
   SCENARIO 6: Operational Cash Flow Bottlenecks
   Calculate the average "Lead Time" (the difference in days between 
   order_date and shipped_date) for each shipping company (shippers). 
   Identify if any specific shipper has a significantly higher average lead 
   time, creating a bottleneck in our cash flow cycle. Also, calculate the 
   percentage of orders for each shipper that missed the required_date.
   ------------------------------------------------------------------------- */

select 
       s.company_name,
      round(AVG(o.shipped_date-o.order_date ),1) as lead_time,
      count(distinct o.order_id ) as total_orders,
      count( case when  o.required_date < o.shipped_date then 1 end ) as late_deliveries,
      round(count( case when  o.required_date < o.shipped_date then 1 end )/count(distinct o.order_id )::decimal,2)*100.0 as miss_rate
      
from  shippers s left join orders o
on s.shipper_id = o.ship_via
where o.shipped_date is not null
group by s.company_name

/* -------------------------------------------------------------------------
   SCENARIO 7: The Pareto Principle (80/20 Rule) Check
   Write a query to find the exact percentage of total historical net revenue 
   generated by the top 20% of our customers (ranked by their total lifetime 
   spend).
   ------------------------------------------------------------------------- */

with Customers_value as (
	select 
	    c.company_name  ,
	    coalesce(round(sum((od.quantity * od.unit_price)*(1-od.discount )):: decimal,2),0) as lifetime_spend
	from customers c left join orders o 
	on c.customer_id = o.customer_id 
	left join order_details od
	on od.order_id = o.order_id 
	group by 1
	order by 2 desc
), 
customers_rank as(

select company_name,lifetime_spend,percent_rank() over (order by lifetime_spend desc ) as ranking
from Customers_value
)
select company_name,lifetime_spend
from customers_rank
where ranking <=.2;





/* -------------------------------------------------------------------------
   SCENARIO 8: Customer Re-activation ("Win-Backs")
   Find the gap in days between consecutive orders for every customer. 
   Identify "Win-Back" customers: those who had a gap of more than 365 days 
   between any two orders. Count how many unique customers fit this profile.
   ------------------------------------------------------------------------- */

	with cte as(
	select o.customer_id ,min(o.order_date ) as first_order
	from orders o 
	group by 1),
	
	cohort as (
	select o.customer_id ,
	       o.order_date,
	       c.first_order,
	       o.order_date-c.first_order as days_diff
	from cte c left join orders o
	on c.customer_id=o.customer_id
	order by 1,2 )
	
select *
from cohort
where days_diff>365




/* -------------------------------------------------------------------------
   SCENARIO 9: Simulated Delinquency (Days Sales Outstanding)
   Assume shipped_date is the day we issue the invoice, and required_date is 
   the day payment is due. Calculate the "Days Late" (required_date minus 
   shipped_date). What is the average "delinquency" in days, broken down by 
   the customer's region?
   ------------------------------------------------------------------------- */

select  
     coalesce ( c.region,'Unspecified') ,
    round(avg( required_date - shipped_date ),1) as delinquency   
from orders o left join customers c 
on o.customer_id =c.customer_id 
group by 1
order by 2 desc


/* -------------------------------------------------------------------------
   SCENARIO 10: The Discount Dependency Test
   Calculate the Average Order Value (AOV) of orders that included at least 
   one discounted line item. Compare this directly to the AOV of orders with 
   strictly zero discounts.
   ------------------------------------------------------------------------- */
select 
ROUND(avg(case when discount=0 then unit_price * quantity end)::DECIMAL,2) as avg_zero_discount_order_value,
ROUND(avg(case when discount<>0 then unit_price * quantity end)::DECIMAL,2) as avg_discount_order_value

from order_details od;






/* -------------------------------------------------------------------------
	   SCENARIO 11: Repeat Purchase Rate (Short-Term Velocity)
	   Identify all customers who have made more than one order. What percentage 
	   of our total customer base placed their second order within exactly 30 days 
	   of their first order?
	   ------------------------------------------------------------------------- */
	with cte as(
	select o.customer_id ,min(o.order_date ) as first_order
	from orders o 
	group by 1),
	
	cohort as (
	select o.customer_id ,
	       o.order_date,
	       c.first_order,
	       o.order_date-c.first_order as days_diff
	from cte c left join orders o
	on c.customer_id=o.customer_id
	order by 1,2 )
	
	
	select 
	     count(distinct case when days_diff >0 and days_diff <31 then customer_id end) as fast_cust,
	     count(distinct customer_id) as total_customers,
	     ROUND(
        (COUNT(DISTINCT CASE WHEN days_diff > 0 AND days_diff <= 30 THEN customer_id END)::numeric / 
         COUNT(DISTINCT customer_id)) * 100, 
    2) AS fast_repeat_percentage
	from cohort;




/* -------------------------------------------------------------------------
   SCENARIO 12: Sales Rep ROI (Revenue per Employee)
   Calculate the total net revenue generated by each sales employee (employees 
   table), their total number of orders handled, and the Average Order Value 
   (AOV) they produce. Rank them by total net revenue.
   ------------------------------------------------------------------------- */

select
      e.employee_id,
      concat(first_name,' ',last_name) as SalesPerson,
      round(sum((od.unit_price * od.quantity)*(1-od.discount)):: numeric,2) as Revenue,
      count(distinct o.order_id) as orders_num,
     ROUND(
        (SUM((od.unit_price * od.quantity) * (1 - od.discount)) / COUNT(DISTINCT o.order_id))::numeric, 
    1) AS AOV  
from employees e left join orders o 
on e.employee_id = o.employee_id 
left join order_details od 
on od.order_id =o.order_id
group by 1
order by 2 desc;



/* -------------------------------------------------------------------------
   SCENARIO 13: Cross-Sell & Market Basket Viability
   Find the single most common pair of category_names bought together in the 
   same order.
   ------------------------------------------------------------------------- */
with cte as (
select od.order_id,c.category_name
from order_details od left join products p 
on p.product_id =od.product_id 
left join categories c 
on c.category_id =p.category_id 
)
select c.category_name,cc.category_name, count(*) as "bought together #"
from cte c  join cte cc 
on c.order_id=cc.order_id
and c.category_name<cc.category_name
group by 1,2
order by 3 desc;



/* -------------------------------------------------------------------------
   SCENARIO 14: Working Capital Locked in Inventory
   Calculate the total capital locked in inventory (units_in_stock * unit_price) 
   for every product. Roll this up by company_name in the suppliers table. 
   Which 3 suppliers account for the highest dollar value of our unsold stock?
   ------------------------------------------------------------------------- */

select  
     s.company_name ,
     sum(p.unit_price * p.units_in_stock) :: int  as "unsold stock Net Value"
from products p left join suppliers s 
on s.supplier_id =p.supplier_id 
group by 1
order by 2 desc
limit 3;


/* -------------------------------------------------------------------------
   SCENARIO 15: Customer Concentration Risk
   Calculate the percentage of total historical net revenue generated by the 
   top 5% of our customers. Then, compare that to the percentage of revenue 
   generated by the bottom 50% of our customers.
   ------------------------------------------------------------------------- */

with top_customers as (
     select
      c.company_name,
      sum((od.unit_price*od.quantity)*(1-od.discount)) ::int as net_value
from customers c left join orders o 
     on c.customer_id = o.customer_id 
left join order_details od 
     on o.order_id = od.order_id
group by 1
having sum((od.unit_price*od.quantity)*(1-od.discount)) is not null
order by net_value desc
),

percentaile as (
select 
  company_name,
  net_value,
 percent_rank() over(order by net_value desc) as perc
 from top_customers
 )

select
case when perc <0.05 then 'top 5%'
     when perc >0.5  then 'bottom 50%'
     else 'middle' end as "Customer Concentration",
     sum (net_value)
from percentaile
group by 1
order by 2 desc;




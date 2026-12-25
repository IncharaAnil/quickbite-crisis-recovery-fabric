# QuickBite Express: Crisis Recovery Analysis in Microsoft Fabric

End-to-end Microsoft Fabric project analyzing a food delivery crisis across 8 Indian cities.
Built for the Codebasics Resume Project Challenge.

![Executive Overview](rpt_page1.png)

## Business problem

QuickBite Express is an online food delivery startup. In June 2025, a food safety scandal and delivery problems hit the business. Orders, ratings and revenue fell sharply.

The goal: measure the damage, find where it hurt most, and recommend how to win customers back.

Data covers January to September 2025:
- Pre-crisis: January to May
- Crisis: June to September

## Tools

- Microsoft Fabric: Lakehouse, Dataflow Gen2, Warehouse, Data pipeline
- Power Query (M) for cleaning
- SQL (T-SQL) for analysis
- Power BI with a Direct Lake semantic model and DAX

## Architecture (medallion)

**Bronze → Silver → Gold → Power BI**

| Layer | Fabric item | What happens |
|---|---|---|
| Bronze | lh_bronze (Lakehouse) | 8 raw CSV files loaded as tables, unchanged |
| Silver | lh_silver (Lakehouse) + Dataflow Gen2 | Cleaning: removed blank and duplicate rows, fixed dates, trimmed text, added Phase (Pre-crisis / Crisis) and SLA_Met columns, merged delivery data into orders, built a date table |
| Gold | wh_gold (Warehouse) | 9 SQL views answering the business questions |
| Model | sm_qb_star (Direct Lake) | Galaxy schema: 2 fact tables, 4 shared dimensions, 12 DAX measures |
| Report | rpt_quickbite (Power BI) | 5-page dashboard |
| Automation | pl_qb_refresh (Data pipeline) | Runs the silver dataflow daily |

![Bronze tables](bronze_table.png)
![Silver merge](project2_silver_merge_fact_order_fact_delivery.png)
![Data model](project2_model_relationships.png)
![Pipeline](project2_pipeline.png)

## Key findings

1. **Orders fell 61%**: from about 22,760 a month before the crisis to about 8,840 during it.
2. **Every city was hit equally**: all 8 cities lost 68–70% of orders, so this was a brand-wide problem, not a local one. Chennai was worst at −70%.
3. **Top restaurant brands collapsed**: Royal Curry Mahal lost 94% of its orders.
4. **Cancellations doubled**: from 6.1% to 11.9%. Ahmedabad was highest at 13%.
5. **Delivery got much slower**: average time rose from 40 to 60 minutes, and on-time delivery fell from 44% to 12%.
6. **Ratings dropped**: from about 4.5 to 2.6 in June, the sharpest monthly fall, and down to 2.3 by September.
7. **Customer complaints**: low-rated crisis reviews focus on food quality, packaging, hygiene and late delivery.
8. **Revenue fell 64%**: from about 7.5M to 2.7M a month, around 19M lost over the 4 crisis months.
9. **Loyal customers left**: 49 of 58 loyal customers stopped ordering, and 26 of them had rated QuickBite above 4.5.
10. **VIP customers left**: the top 5% of spenders (4,342 customers) went from 11,822 orders to just 762, and their average rating fell from 4.50 to 2.52.

![Revenue loss](project2_gold_q8_revenue_loss.png)
![Loyalty impact](project2_gold_q9_loyalty_impact.png)
![VIP customers](gold_q10_vip_customers.png)

## Dashboard

| Page | Shows |
|---|---|
| 1. Executive Overview | KPI cards, monthly trend with a metric switch (Orders / Revenue / Avg Rating), cancellation rate by city |
| 2. City and Restaurant Analysis | Restaurants with the biggest order drop, orders by city |
| 3. Delivery and SLA Analysis | Average delivery time by month, on-time delivery by city |
| 4. Ratings and Sentiment Analysis | Average rating by month, word cloud of low-rated crisis reviews |
| 5. Customers at Risk | Top customers who stopped ordering, order drop by city |

![City and Restaurant Analysis](rpt_page2.png)
![Delivery and SLA Analysis](rpt_page3.png)
![Ratings and Sentiment Analysis](rpt_page4.png)
![Customers at Risk](rpt_page5.png)

Full dashboard: [dashboard.pdf](dashboard.pdf)

## Recommendations

1. **Fix food safety first, and say so publicly**: audit partner restaurants, starting with brands that lost the most orders, and share the results with customers.
2. **Win back VIP and loyal customers**: they left the fastest. Send personal apology offers and free delivery to customers who ordered before the crisis and stopped.
3. **Fix delivery speed**: on-time delivery fell to 12%. Add delivery partners at peak hours and set realistic delivery time promises.
4. **Reduce cancellations**: look into why Ahmedabad and other high-cancellation cities cancel more.
5. **Improve packaging**: "packaging" is one of the top complaint words.
6. **Track recovery monthly**: use this dashboard to watch orders, ratings and on-time delivery return to pre-crisis levels.

## Files

| File | Contents |
|---|---|
| Project 2 QuickBite - Gold SQL.sql | All gold layer SQL views with insights |
| Project 2 QuickBite - DAX measures.dax | All DAX measures and the field parameter |
| dashboard.pdf | The 5-page Power BI report |
| *.png | Screenshots of each stage |

## What I learned

- Building a full medallion pipeline in Microsoft Fabric without PySpark
- Writing SQL with CTEs, window functions (LAG, NTILE) and views
- Designing a galaxy schema with two fact tables and shared dimensions
- DAX with CALCULATE, SUMX, DIVIDE and field parameters
- Checking Power BI results against SQL to make sure the numbers match
- Claude guided me throughout the project, and I did the hands-on build in Fabric myself

## Acknowledgements

Thanks to Codebasics for the challenge and dataset. My Fabric journey began with their "Master Microsoft Fabric with AI in 2 days" workshop.

**Author:** Inchara Nagaraj

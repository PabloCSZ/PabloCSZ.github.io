-- ============================================================================
-- QUERY 1: Assortment Profitability & Margin Leakage
-- Goal: Join individual order line items to the product catalog to measure
--       net revenue, net profit, profit margin, and revenue lost to returns
--       and cancellations across every product category.
-- ============================================================================

-- STEP 1: Aggregate item counts, completed sales, and returned revenue by category.
--         BigQuery's columnar engine only scans the 7 referenced columns across
--         order_items and products, ignoring all unused columns.
WITH category_metrics AS (
  SELECT
    p.category,                                                      -- Product category (e.g., Jeans, Outerwear)
    COUNT(oi.id) AS total_items_ordered,                             -- Total line items placed (all statuses)
    COUNTIF(oi.status = 'Complete')  AS completed_items,             -- Items successfully delivered and completed
    COUNTIF(oi.status = 'Returned')  AS returned_items,              -- Items returned by the customer
    COUNTIF(oi.status = 'Cancelled') AS cancelled_items,             -- Items cancelled before fulfillment

    -- Revenue & supplier cost counted ONLY on Completed sales (realized business)
    ROUND(SUM(IF(oi.status = 'Complete', oi.sale_price, 0)), 2) AS net_revenue,
    ROUND(SUM(IF(oi.status = 'Complete', p.cost, 0)), 2)        AS net_cost,

    -- Gross sales value lost specifically to customer returns (margin leakage)
    ROUND(SUM(IF(oi.status = 'Returned', oi.sale_price, 0)), 2) AS returned_revenue
  FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
  JOIN `bigquery-public-data.thelook_ecommerce.products` AS p
    ON oi.product_id = p.id                                          -- Link each line item to its catalog product
  GROUP BY p.category
)

-- STEP 2: Calculate return/cancel rates, net profit, profit margin, and profit rank.
--         SAFE_DIVIDE() prevents division-by-zero errors by returning NULL if denominator = 0.
SELECT
  category,
  total_items_ordered,
  completed_items,

  -- % of all ordered items that were returned or cancelled
  ROUND(SAFE_DIVIDE(returned_items, total_items_ordered) * 100, 2)  AS return_rate_pct,
  ROUND(SAFE_DIVIDE(cancelled_items, total_items_ordered) * 100, 2) AS cancel_rate_pct,

  -- Realized financial performance (Completed sales only)
  net_revenue,
  ROUND(net_revenue - net_cost, 2)                                  AS net_profit,
  ROUND(SAFE_DIVIDE(net_revenue - net_cost, net_revenue) * 100, 2)  AS net_margin_pct,
  returned_revenue,

  -- Window function ranking categories from highest (1) to lowest net profit
  RANK() OVER (ORDER BY (net_revenue - net_cost) DESC)              AS profit_rank
FROM category_metrics
ORDER BY profit_rank;
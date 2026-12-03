-- ============================================================================
-- QUERY 2B: "Hook" Product Categories (Entry Purchase vs. Repeat Rate)
-- Goal: Identify the VERY FIRST product category each customer ever bought,
--       and calculate what % of those buyers came back for a 2nd+ order.
-- ============================================================================

-- STEP 1: Join line items to products and keep only valid purchases
--         (excluding cancelled or returned items).
WITH valid_items AS (
  SELECT
    oi.user_id,
    oi.order_id,
    oi.id AS order_item_id,                            -- Unique ID for each individual item row
    oi.created_at,                                     -- Timestamp when the item was ordered
    p.category                                         -- Product category (e.g., Jeans, Outerwear)
  FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
  JOIN `bigquery-public-data.thelook_ecommerce.products` AS p
    ON oi.product_id = p.id
  WHERE oi.status NOT IN ('Cancelled', 'Returned')
),

-- STEP 2: Count total distinct orders placed by each customer over their lifetime.
--         Result has 1 row per customer.
user_order_counts AS (
  SELECT
    user_id,
    COUNT(DISTINCT order_id) AS total_orders           -- 1 = one-time buyer; >1 = repeat customer
  FROM valid_items
  GROUP BY user_id
),

-- STEP 3: Rank every item a customer ever bought in chronological order.
--         PARTITION BY user_id restarts the counter at 1 for each new customer.
--         order_item_id ASC breaks ties if a user bought 2 items in the exact same second.
first_purchase AS (
  SELECT
    user_id,
    category AS first_category,
    ROW_NUMBER() OVER (
      PARTITION BY user_id
      ORDER BY created_at ASC, order_item_id ASC
    ) AS rn                                            -- rn = 1 flags the customer's entry item
  FROM valid_items
)

-- STEP 4: Keep only each customer's entry item (rn = 1), attach their lifetime
--         order count, and calculate the repeat-buyer rate per starting category.
SELECT
  fp.first_category,                                   -- Category of the customer's very first item
  COUNT(fp.user_id) AS acquired_customers,             -- Total customers who started in this category
  COUNTIF(uoc.total_orders > 1) AS repeat_customers,   -- How many later placed a 2nd+ order
  ROUND(
    SAFE_DIVIDE(COUNTIF(uoc.total_orders > 1), COUNT(fp.user_id)) * 100,
    2
  ) AS repeat_rate_pct                                 -- % of starting buyers who became repeat buyers
FROM first_purchase AS fp
JOIN user_order_counts AS uoc
  ON fp.user_id = uoc.user_id
WHERE fp.rn = 1                                        -- Filter to 1 row per customer (entry item only)
GROUP BY fp.first_category
ORDER BY repeat_rate_pct DESC;
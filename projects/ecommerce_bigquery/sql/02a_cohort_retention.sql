-- ============================================================================
-- QUERY 2A: Monthly Customer Cohort Retention Matrix
-- Goal: Group new buyers by the month of their FIRST purchase (cohort_month)
--       and measure what % of each group returns to buy in Months 1, 2, 3...
-- ============================================================================

-- STEP 1: Keep only valid purchases (exclude cancelled/returned orders)
--         and round each order timestamp down to the 1st of its month.
WITH valid_orders AS (
  SELECT
    user_id,
    order_id,
    DATE_TRUNC(DATE(created_at), MONTH) AS order_month   -- e.g., 2026-01-19 -> 2026-01-01
  FROM `bigquery-public-data.thelook_ecommerce.orders`
  WHERE status NOT IN ('Cancelled', 'Returned')
),

-- STEP 2: Assign every customer to their permanent "cohort" (their very first purchase month).
--         Result has 1 row per unique customer.
user_cohorts AS (
  SELECT
    user_id,
    MIN(order_month) AS cohort_month                     -- The month this user first became a customer
  FROM valid_orders
  GROUP BY user_id
),

-- STEP 3: Attach each user's cohort_month back to ALL of their orders,
--         and count how many months passed between their first order and each later order.
cohort_activity AS (
  SELECT
    c.cohort_month,
    -- Age of the cohort at the time of the order (0 = first month, 1 = next month, etc.)
    DATE_DIFF(v.order_month, c.cohort_month, MONTH) AS months_since_first_order,
    -- Count unique customers from this cohort who placed >= 1 order in that specific month
    COUNT(DISTINCT v.user_id) AS active_users
  FROM valid_orders AS v
  JOIN user_cohorts AS c
    ON v.user_id = c.user_id
  -- Keep only cohorts acquired in the last 12 months so the final heatmap stays readable
  WHERE c.cohort_month >= DATE_SUB(DATE_TRUNC(CURRENT_DATE(), MONTH), INTERVAL 12 MONTH)
  GROUP BY c.cohort_month, months_since_first_order
),

-- STEP 4: Pull out each cohort's starting size (Month 0 active_users = total new buyers)
--         so we can use it as the fixed denominator for retention_rate_pct.
cohort_sizes AS (
  SELECT
    cohort_month,
    active_users AS cohort_size
  FROM cohort_activity
  WHERE months_since_first_order = 0
)

-- STEP 5: Final output — divide each month's returning users by the cohort's original size.
SELECT
  a.cohort_month,                                        -- Acquisition month (e.g., 2026-01-01)
  s.cohort_size,                                         -- Total brand-new buyers in that month (fixed denominator)
  a.months_since_first_order,                            -- 0 = acquisition month, 1 = 1 month later, etc. (non-cumulative)
  a.active_users,                                        -- How many of those original buyers ordered in that specific month
  ROUND(SAFE_DIVIDE(a.active_users, s.cohort_size) * 100, 2) AS retention_rate_pct
FROM cohort_activity AS a
JOIN cohort_sizes AS s
  ON a.cohort_month = s.cohort_month
ORDER BY a.cohort_month, a.months_since_first_order;
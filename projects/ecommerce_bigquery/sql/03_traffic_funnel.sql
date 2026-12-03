-- ============================================================================
-- QUERY 3: Marketing Channel Funnel & Cart Abandonment (Readable CTE Version)
-- Goal: Collapse 2.4M raw website clicks into individual browsing sessions
--       and measure product-to-cart, cart-to-purchase, and cart abandonment
--       rates across each marketing traffic source.
-- ============================================================================

-- STEP 1: Flag each individual website click with simple TRUE/FALSE columns.
--         Result still has 1 row per click (~2.4M rows).
WITH clicked_steps AS (
  SELECT
    session_id,
    traffic_source,                                    -- Marketing channel (e.g., Email, Adwords, Organic)
    event_type = 'product'  AS is_product_click,       -- TRUE if this click viewed a product page
    event_type = 'cart'     AS is_cart_click,          -- TRUE if this click added an item to the cart
    event_type = 'purchase' AS is_purchase_click       -- TRUE if this click completed checkout
  FROM `bigquery-public-data.thelook_ecommerce.events`
),

-- STEP 2: Sessionize the clickstream — collapse all clicks into 1 row per session.
--         LOGICAL_OR() returns TRUE if the step happened at least once in that session.
session_funnel AS (
  SELECT
    session_id,
    traffic_source,
    LOGICAL_OR(is_product_click)  AS viewed_product,
    LOGICAL_OR(is_cart_click)     AS added_to_cart,
    LOGICAL_OR(is_purchase_click) AS completed_purchase
  FROM clicked_steps
  GROUP BY session_id, traffic_source
),

-- STEP 3: Count how many sessions reached each funnel stage per marketing channel.
--         Separating counts here keeps the final percentage formulas clean.
channel_counts AS (
  SELECT
    traffic_source,
    COUNT(session_id)           AS total_sessions,     -- All browsing sessions from this channel
    COUNTIF(viewed_product)     AS product_sessions,   -- Sessions that viewed >= 1 product
    COUNTIF(added_to_cart)      AS cart_sessions,      -- Sessions that added >= 1 item to cart
    COUNTIF(completed_purchase) AS purchase_sessions   -- Sessions that completed checkout
  FROM session_funnel
  GROUP BY traffic_source
)

-- STEP 4: Final output — calculate stage-to-stage conversion and abandonment rates.
SELECT
  traffic_source,
  total_sessions,
  product_sessions,
  cart_sessions,
  purchase_sessions,

  -- % of product viewers who added something to their cart
  ROUND(SAFE_DIVIDE(cart_sessions, product_sessions) * 100,2) AS product_to_cart_pct,
  -- % of cart sessions that actually completed checkout
  ROUND(SAFE_DIVIDE(purchase_sessions, cart_sessions) * 100,2) AS cart_to_purchase_pct,
  -- % of cart sessions that left WITHOUT purchasing (Cart Abandonment Rate)
  ROUND(SAFE_DIVIDE(cart_sessions - purchase_sessions, cart_sessions) * 100,2) AS cart_abandonment_pct,
  -- Overall end-to-end session conversion rate
  ROUND(SAFE_DIVIDE(purchase_sessions, total_sessions) * 100,2) AS overall_conversion_pct
FROM channel_counts
ORDER BY overall_conversion_pct DESC;
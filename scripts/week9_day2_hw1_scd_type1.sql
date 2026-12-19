
-- =====================================
-- Week 9 - Day 2
-- Homework 1: SCD Type 1 on dim_seller
-- =====================================


-- STEP 1: Check duplicate seller_id
-- Expected: 0 rows

SELECT
    seller_id,
    COUNT(*) AS total
FROM dw.dim_seller
GROUP BY seller_id
HAVING COUNT(*) > 1;


-- STEP 2: Check UNIQUE constraint
-- seller_id already has a UNIQUE constraint

SELECT conname, contype
FROM pg_constraint
WHERE conrelid = 'dw.dim_seller'::regclass;


-- STEP 3: Check seller data in staging

SELECT
    seller_id,
    city,
    state
FROM staging.sellers
ORDER BY seller_id
LIMIT 10;


-- STEP 4: Initial UPSERT
-- Insert new sellers or update changed sellers

INSERT INTO dw.dim_seller
    (seller_id, city, state)
SELECT
    seller_id,
    city,
    state
FROM staging.sellers
ON CONFLICT (seller_id)
DO UPDATE SET
    city = EXCLUDED.city,
    state = EXCLUDED.state
WHERE (
    dw.dim_seller.city,
    dw.dim_seller.state
)
IS DISTINCT FROM (
    EXCLUDED.city,
    EXCLUDED.state
);


-- STEP 5: Record original DW row count

DROP TABLE IF EXISTS hw1_row_count;

CREATE TEMP TABLE hw1_row_count AS
SELECT COUNT(*) AS before_count
FROM dw.dim_seller;

SELECT * FROM hw1_row_count;


-- STEP 6: Update one seller's city in staging

UPDATE staging.sellers
SET city = 'Yangon'
WHERE seller_id = '0015a82c2db000af6aaaf3ae2ecb0532';


-- Check updated staging data

SELECT
    seller_id,
    city,
    state
FROM staging.sellers
WHERE seller_id = '0015a82c2db000af6aaaf3ae2ecb0532';


-- STEP 7: Run UPSERT again
-- Update the existing seller in DW

INSERT INTO dw.dim_seller
    (seller_id, city, state)
SELECT
    seller_id,
    city,
    state
FROM staging.sellers
ON CONFLICT (seller_id)
DO UPDATE SET
    city = EXCLUDED.city,
    state = EXCLUDED.state
WHERE (
    dw.dim_seller.city,
    dw.dim_seller.state
)
IS DISTINCT FROM (
    EXCLUDED.city,
    EXCLUDED.state
);


-- STEP 8: Verify new city in DW

SELECT
    seller_id,
    city,
    state
FROM dw.dim_seller
WHERE seller_id = '0015a82c2db000af6aaaf3ae2ecb0532';


-- STEP 9: Check one row for the seller
-- Expected: total = 1

SELECT
    seller_id,
    COUNT(*) AS total
FROM dw.dim_seller
WHERE seller_id = '0015a82c2db000af6aaaf3ae2ecb0532'
GROUP BY seller_id;


-- STEP 10: Check row count unchanged
-- Expected: PASS

SELECT
    b.before_count,
    a.after_count,
    CASE
        WHEN b.before_count = a.after_count
        THEN 'PASS'
        ELSE 'FAIL'
    END AS row_count_check
FROM hw1_row_count b
CROSS JOIN (
    SELECT COUNT(*) AS after_count
    FROM dw.dim_seller
) a;

-- testing
CREATE TABLE IF NOT EXISTS staging.order_items_wm_backup ( -- backup watermark
    table_name TEXT PRIMARY KEY,
    last_loaded_ts TIMESTAMP NOT NULL
);

DELETE FROM staging.order_items_wm_backup -- Remove old backup
WHERE table_name = 'order_items';

INSERT INTO staging.order_items_wm_backup (
    table_name,
    last_loaded_ts
)
SELECT
    table_name,
    last_loaded_ts
FROM staging.etl_control
WHERE table_name = 'order_items'; -- Save current watermark

SELECT *
FROM staging.order_items_wm_backup;
----

-- Clean Record
 
SELECT *
FROM raw.order_items
WHERE order_id = '0010dedd556712d7bb69a19cb7bbd37a'
  AND order_item_id = 900;



-- TEST 1: Insert one clean test record

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    '0010dedd556712d7bb69a19cb7bbd37a',
    900,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-01 10:00:00',
    100.00,
    10.00
);  -- insert test record


SELECT *
FROM raw.order_items
WHERE order_id = '0010dedd556712d7bb69a19cb7bbd37a'
  AND order_item_id = 900;

--

CALL staging.load_order_items_incremental();  -- Run incremental ETL

--


-- DQ Test

-- INVALID_PRICE

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    '0010dedd556712d7bb69a19cb7bbd37a',
    901,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-02 10:00:00',
    0,
    10
);  -- Insert invalid price record



-- NEGATIVE_FREIGHT

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    '0010dedd556712d7bb69a19cb7bbd37a',
    902,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-03 10:00:00',
    100,
    -10
); -- Insert negative freigh record



CALL staging.load_order_items_incremental();

SELECT
    business_key,
    reason,
    row_data
FROM staging.rejected_rows
WHERE table_name = 'order_items'
ORDER BY reject_id DESC;

--
--  ORPHAN_ORDER
-- Temporary order for ORPHAN_ORDER testing

INSERT INTO raw.orders (
    order_id,
    customer_id,
    order_status,
    order_purchase_timestamp
)
VALUES (
    'TEST_ORPHAN_ORDER_001',
    NULL,
    'created',
    '2030-01-04 10:00:00'
);


INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    'TEST_ORPHAN_ORDER_001',
    903,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-04 10:00:00',
    100,
    10
);

CALL staging.load_order_items_incremental();

---


-- ORPHAN_PRODUCT

INSERT INTO raw.products (
    product_id,
    product_category_name
)
VALUES (
    'TEST_ORPHAN_PRODUCT_001',
    'test_category'
);


-- intsert into order_item

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    '0010dedd556712d7bb69a19cb7bbd37a',
    904,
    'TEST_ORPHAN_PRODUCT_001',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-05 10:00:00',
    100,
    10
);

CALL staging.load_order_items_incremental();

SELECT
    business_key,
    reason,
    row_data
FROM staging.rejected_rows
WHERE table_name = 'order_items'
ORDER BY reject_id DESC;

--

SELECT *
FROM staging.etl_control
WHERE table_name = 'order_items';

----

ALTER TABLE raw.order_items
DROP CONSTRAINT order_items_pkey;

SELECT
    conname,
    contype
FROM pg_constraint
WHERE conrelid = 'raw.order_items'::regclass;


-- DUPLICATE TEST

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES
(
    '0010dedd556712d7bb69a19cb7bbd37a',
    905,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-06 10:00:00',
    100,
    10
),
(
    '0010dedd556712d7bb69a19cb7bbd37a',
    905,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-07 10:00:00',
    150,
    10
); -- Insert duplicate records




CALL staging.load_order_items_incremental();
--

CALL staging.load_order_items_incremental();



-- Forced Failure Test
SELECT last_loaded_ts
FROM staging.etl_control
WHERE table_name = 'order_items';

CREATE OR REPLACE FUNCTION staging.test_force_failure()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'Forced failure for homework test';
END;
$$;

CREATE TRIGGER trg_test_force_failure
BEFORE INSERT ON staging.order_items
FOR EACH ROW
EXECUTE FUNCTION staging.test_force_failure();

INSERT INTO raw.order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
VALUES (
    '0010dedd556712d7bb69a19cb7bbd37a',
    906,
    '00066f42aeeb9f3007548bb9d3f33c38',
    '48436dade18ac8b2bce089ec2a041202',
    '2030-01-08 10:00:00',
    100,
    10
); -- Insert valid record to trigger forced failure

CALL staging.load_order_items_incremental();

SELECT last_loaded_ts
FROM staging.etl_control
WHERE table_name = 'order_items';


DROP TRIGGER IF EXISTS trg_test_force_failure
ON staging.order_items;

DROP FUNCTION IF EXISTS staging.test_force_failure();
--

-- Cleanup Test Data
DELETE FROM raw.order_items -- Remove test rows from raw table
WHERE order_item_id BETWEEN 900 AND 906;


DELETE FROM staging.order_items -- Remove loaded test rows from staging table
WHERE order_item_id BETWEEN 900 AND 906;

--
--Restore Primary Key
ALTER TABLE raw.order_items
ADD CONSTRAINT order_items_pkey
PRIMARY KEY (order_id, order_item_id);

---


DELETE FROM raw.orders -- Remove temporary orphan order
WHERE order_id = 'TEST_ORPHAN_ORDER_001';


DELETE FROM raw.products -- Remove temporary orphan product
WHERE product_id = 'TEST_ORPHAN_PRODUCT_001';

--

UPDATE staging.etl_control -- Restore Original Watermark
SET last_loaded_ts = (
    SELECT last_loaded_ts
    FROM staging.order_items_wm_backup
    WHERE table_name = 'order_items'
)
WHERE table_name = 'order_items';

SELECT *
FROM staging.etl_control
WHERE table_name = 'order_items';

--
-- ETL LOG
SELECT *
FROM staging.etl_log
WHERE step_name = 'load_order_items_incremental'
ORDER BY log_id;


--  REJECTED ROWS
SELECT
    business_key,
    reason,
    row_data
FROM staging.rejected_rows
WHERE table_name = 'order_items'
ORDER BY reject_id DESC;


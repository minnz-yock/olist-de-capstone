
CREATE OR REPLACE PROCEDURE staging.load_order_items_incremental()
LANGUAGE plpgsql AS $$

DECLARE
    v_run_id    UUID := gen_random_uuid();
    v_log_id    BIGINT;
    v_wm_from   TIMESTAMP;
    v_wm_to     TIMESTAMP;
    v_read      INT := 0;
    v_rejected  INT := 0;
    v_loaded    INT := 0;

BEGIN
    INSERT INTO staging.etl_control (table_name)
    VALUES ('order_items')
    ON CONFLICT (table_name) DO NOTHING;

    SELECT last_loaded_ts
    INTO v_wm_from
    FROM staging.etl_control
    WHERE table_name = 'order_items';


    INSERT INTO staging.etl_log
        (run_id, step_name, started_at, status, watermark_from)
    VALUES
        (v_run_id, 'load_order_items_incremental', clock_timestamp(), 'RUNNING', v_wm_from)
    RETURNING log_id INTO v_log_id;


    BEGIN
        DROP TABLE IF EXISTS tmp_order_items_delta;

        CREATE TEMP TABLE tmp_order_items_delta AS
        SELECT
            d.*,
            CASE
                WHEN d.order_id IS NULL
                     OR d.order_item_id IS NULL
                    THEN 'NULL_KEY'

                WHEN d.price IS NULL OR d.price <= 0
                    THEN 'INVALID_PRICE'

                WHEN d.freight_value < 0
                    THEN 'NEGATIVE_FREIGHT'

                WHEN NOT EXISTS (
                    SELECT 1
                    FROM staging.orders o
                    WHERE o.order_id = d.order_id
                )
                    THEN 'ORPHAN_ORDER'

                WHEN NOT EXISTS (
                    SELECT 1
                    FROM staging.products p
                    WHERE p.product_id = d.product_id
                )
                    THEN 'ORPHAN_PRODUCT'
            END AS dq_reason

        FROM (
            SELECT DISTINCT ON (order_id, order_item_id)
                order_id,
                order_item_id::INT AS order_item_id,
                product_id,
                seller_id,
                NULLIF(shipping_limit_date::TEXT, '')::TIMESTAMP AS shipping_limit_ts,
                price::NUMERIC(10,2) AS price,
                freight_value::NUMERIC(10,2) AS freight_value,
                price::NUMERIC(10,2) + freight_value::NUMERIC(10,2) AS total_value
            FROM raw.order_items
            WHERE NULLIF(shipping_limit_date::TEXT, '')::TIMESTAMP > v_wm_from
            ORDER BY
                order_id,
                order_item_id,
                NULLIF(shipping_limit_date::TEXT, '')::TIMESTAMP DESC

        ) d;

        SELECT
            COUNT(*),
            COUNT(*) FILTER (WHERE dq_reason IS NOT NULL)
        INTO
            v_read,
            v_rejected
        FROM tmp_order_items_delta;

        INSERT INTO staging.rejected_rows 	-- insert rejected rows
            (run_id, table_name, business_key, reason, row_data)

        SELECT
            v_run_id,
            'order_items',
            order_id || '-' || order_item_id::TEXT,
            dq_reason,
            to_jsonb(t) - 'dq_reason'

        FROM tmp_order_items_delta t
        WHERE dq_reason IS NOT NULL;

        INSERT INTO staging.order_items AS target
            (
                order_id,
                order_item_id,
                product_id,
                seller_id,
                shipping_limit_ts,
                price,
                freight_value,
                total_value,
                updated_at
            )

        SELECT
            order_id,
            order_item_id,
            product_id,
            seller_id,
            shipping_limit_ts,
            price,
            freight_value,
            total_value,
            clock_timestamp()

        FROM tmp_order_items_delta
        WHERE dq_reason IS NULL

        ON CONFLICT (order_id, order_item_id)
        DO UPDATE SET
            product_id        = EXCLUDED.product_id,
            seller_id         = EXCLUDED.seller_id,
            shipping_limit_ts = EXCLUDED.shipping_limit_ts,
            price             = EXCLUDED.price,
            freight_value     = EXCLUDED.freight_value,
            total_value       = EXCLUDED.total_value,
            updated_at        = clock_timestamp();

        GET DIAGNOSTICS v_loaded = ROW_COUNT;

        SELECT MAX(shipping_limit_ts)
        INTO v_wm_to
        FROM tmp_order_items_delta;

        IF v_wm_to IS NOT NULL THEN

            UPDATE staging.etl_control
            SET last_loaded_ts = v_wm_to
            WHERE table_name = 'order_items';

        ELSE
            v_wm_to := v_wm_from;
        END IF;

        UPDATE staging.etl_log
        SET
            status = 'SUCCESS',
            finished_at = clock_timestamp(),
            rows_read = v_read,
            rows_loaded = v_loaded,
            rows_rejected = v_rejected,
            watermark_to = v_wm_to
        WHERE log_id = v_log_id;

        RAISE NOTICE
            'order_items incremental: read %, loaded %, rejected %, watermark % -> %',
            v_read, v_loaded, v_rejected, v_wm_from, v_wm_to;

    EXCEPTION WHEN OTHERS THEN

        UPDATE staging.etl_log  -- Log failure
        SET
            status = 'FAILED',
            finished_at = clock_timestamp(),
            message = SQLERRM
        WHERE log_id = v_log_id;

        RAISE WARNING
            'load_order_items_incremental FAILED: %',
            SQLERRM;

    END;

END $$;

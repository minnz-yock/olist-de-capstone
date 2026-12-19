
from pathlib import Path
import os
import pandas as pd

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data" / "raw"
OUTPUT_DIR = BASE_DIR / "data" / "output"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

ORDERS_PATH = DATA_DIR / "olist_orders_dataset.csv"
CUSTOMERS_PATH = DATA_DIR / "olist_customers_dataset.csv"
PARTITION_PATH = OUTPUT_DIR / "sales_by_state"

orders = pd.read_csv(
    ORDERS_PATH,
    dtype={
        "order_id": "string",
        "customer_id": "string"
    },
    parse_dates=["order_purchase_timestamp"]
)

customers = pd.read_csv(
    CUSTOMERS_PATH,
    dtype={
        "customer_id": "string",
        "customer_zip_code_prefix": "string"
    }
)

df = orders.merge(
    customers,
    on="customer_id"
)

df.to_parquet(
    PARTITION_PATH,
    partition_cols=["customer_state"],
    index=False
)

sp_data = pd.read_parquet(
    PARTITION_PATH,
    filters=[("customer_state", "==", "SP")]
)

folder_count = sum(
    1
    for _, dirs, _ in os.walk(PARTITION_PATH)
    for folder in dirs
    if folder.startswith("customer_state=")
)

sp_row_count = len(sp_data)

print("Partition folder count:", folder_count)
print("SP row count:", sp_row_count)


import os
import pandas as pd
from dotenv import load_dotenv

load_dotenv()

DATA_DIR = os.getenv("DATA_DIR", "data/raw")

orders = pd.read_csv(f"{DATA_DIR}/olist_orders_dataset.csv")
items = pd.read_csv(f"{DATA_DIR}/olist_order_items_dataset.csv")
customers = pd.read_csv(f"{DATA_DIR}/olist_customers_dataset.csv")

df = orders.merge(items, on="order_id").merge(customers, on="customer_id")

df["purchase_month"] = (
    pd.to_datetime(df["order_purchase_timestamp"])
    .dt.strftime("%Y-%m")
)

df.to_parquet(
    "sales_by_month",
    partition_cols=["purchase_month"],
    compression="zstd",
    index=False
)

result = pd.read_parquet(
    "sales_by_month",
    filters=[("purchase_month", "==", "2018-03")]
)

print(df.shape)
print(df["purchase_month"].head(3))
print(result)

from pathlib import Path
import pandas as pd

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data" / "raw"
OUTPUT_DIR = BASE_DIR / "data" / "output"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)


CSV_PATH = DATA_DIR / "olist_order_reviews_dataset.csv"
PARQUET_PATH = OUTPUT_DIR / "olist_order_reviews.parquet"

reviews = pd.read_csv(
    CSV_PATH,
    encoding="utf-8",
    dtype={
        "review_id": "string",
        "order_id": "string"
    },
    parse_dates=[
        "review_creation_date",
        "review_answer_timestamp"
    ]
)


reviews.to_parquet(
    PARQUET_PATH,
    index=False
)

reviews_parquet = pd.read_parquet(PARQUET_PATH)

print(reviews_parquet.head())
print(reviews_parquet.dtypes)

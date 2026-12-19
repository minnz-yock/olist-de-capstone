import os
import json
from pathlib import Path

import pandas as pd
import requests
from dotenv import load_dotenv


BASE_DIR = Path(__file__).resolve().parent.parent

load_dotenv(BASE_DIR / ".env", override=True)

data_dir = os.getenv("DATA_DIR")
output_dir = os.getenv("OUTPUT_DIR")

EXCHANGE_API_URL = os.getenv("EXCHANGE_API_URL")
EXCHANGE_API_KEY = os.getenv("EXCHANGE_API_KEY")

if not all([
    data_dir,
    output_dir,
    EXCHANGE_API_URL,
    EXCHANGE_API_KEY
]):
    raise RuntimeError("Missing configuration in .env")

DATA_DIR = BASE_DIR / data_dir
OUTPUT_DIR = BASE_DIR / output_dir

ITEMS_CSV = DATA_DIR / "olist_order_items_dataset.csv"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

FAILED_FILE = OUTPUT_DIR / "failed_currencies.json"


CURRENCIES = {
    "us_dollar": "USD",
    "thai_baht": "THB",
    "euro": "EUR",
    "japanese_yen": "JPY",
    "myanmar_kyat": "MMK"
}

MAX_FAILURES = 3


# ---------- 3. API FUNCTION ----------

def get_rate(code):

    url = (
        f"{EXCHANGE_API_URL}/"
        f"{EXCHANGE_API_KEY}/pair/BRL/{code}"
    )

    response = requests.get(url, timeout=10)
    data = response.json()

    if data["result"] != "success":
        raise RuntimeError(data["error-type"])

    return data["conversion_rate"]


items = pd.read_csv(ITEMS_CSV)

print("Total rows:", len(items))


# ---------- 5. RERUN PREVIOUS FAILURES ----------

if FAILED_FILE.exists():

    previous = json.loads(FAILED_FILE.read_text())

    CURRENCIES = {
        name: code
        for name, code in CURRENCIES.items()
        if name in previous
    }

    print("Rerunning only:", list(CURRENCIES))


ok, failed = {}, {}

for name, code in CURRENCIES.items():

    try:
        rate = get_rate(code)

        currency_items = items.copy()

        currency_items[f"price_{code.lower()}"] = (
            currency_items["price"] * rate
        ).round(2)

        output_file = OUTPUT_DIR / f"order_items_{name}.parquet"

        currency_items.to_parquet(output_file, index=False)

        ok[name] = len(currency_items)

        print(f"OK: {name}")

    except Exception as e:

        failed[name] = f"{type(e).__name__}: {e}"

        print(f"FAIL: {name} - {type(e).__name__}")

        if len(failed) >= MAX_FAILURES:
            print("STOP: 3 failures - check API Key or configuration.")
            break


print("\n========== RUN REPORT ==========")

print(f"OK: {len(ok)}")
print(f"FAILED: {len(failed)}")

for name, reason in failed.items():
    print(f"- {name}: {reason}")


if failed:

    FAILED_FILE.write_text(
        json.dumps(failed, indent=2)
    )

    print("Saved failures to failed_currencies.json")

elif FAILED_FILE.exists():

    FAILED_FILE.unlink()

    print("All failures fixed - failed_currencies.json removed.")

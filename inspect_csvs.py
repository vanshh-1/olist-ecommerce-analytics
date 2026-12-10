import pandas as pd
from pathlib import Path

data_dir = Path("data")

primary_keys = {
    "olist_customers_dataset.csv": ["customer_id"],
    "olist_geolocation_dataset.csv": ["geolocation_zip_code_prefix"],
    "olist_order_items_dataset.csv": ["order_id", "order_item_id"],
    "olist_order_payments_dataset.csv": ["order_id", "payment_sequential"],
    "olist_order_reviews_dataset.csv": ["review_id"],
    "olist_orders_dataset.csv": ["order_id"],
    "olist_products_dataset.csv": ["product_id"],
    "olist_sellers_dataset.csv": ["seller_id"],
    "product_category_name_translation.csv": ["product_category_name"],
}

for file_path in sorted(data_dir.glob("*.csv")):
    print("=" * 70)
    print(f"FILE: {file_path.name}")
    
    df = pd.read_csv(file_path, dtype=str, keep_default_na=False, encoding="utf-8")
    
    print(f"COLUMNS ({len(df.columns)}): {list(df.columns)}")
    
    pk = primary_keys.get(file_path.name)
    if pk:
        total_rows = len(df)
        unique_rows = len(df.drop_duplicates(subset=pk))
        is_unique = total_rows == unique_rows
        print(f"PK {pk} UNIQUE?: {is_unique} ({unique_rows:,} unique / {total_rows:,} rows)")
    
    empty_counts = {col: (df[col] == "").sum() for col in df.columns if (df[col] == "").sum() > 0}
    print(f"EMPTY STRING COUNTS: {empty_counts if empty_counts else 'None'}")
    
    print("SAMPLE ROWS (first 2):")
    print(df.head(2).to_string(index=False))


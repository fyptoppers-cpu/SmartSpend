"""Keyword baseline (PROP §8 Point 4). Generic category words only, no brand names, so the
baseline is not trained on the evaluation merchants. Also used as the runtime fallback adapter.
Imported by ml/src/train_categorizer.py so both use exactly the same rules."""
import re

KEYWORDS: dict[str, list[str]] = {
    "Food": ["restaurant", "food", "cafe", "coffee", "pizza", "burger", "biryani", "bakery", "sweets",
             "kitchen", "grill", "bbq", "karahi", "dhaba", "tea", "chai", "juice", "grocery", "mart",
             "supermarket", "meat", "dairy", "fruit"],
    "Transport": ["ride", "taxi", "cab", "bus", "rail", "railway", "metro", "fuel", "petrol", "diesel",
                  "cng", "toll", "airline", "air", "airways", "travel", "transport", "parking", "motors"],
    "Shopping": ["store", "shop", "fashion", "clothing", "apparel", "shoes", "footwear", "boutique",
                 "mall", "outlet", "electronics", "mobiles", "furniture", "textile", "lawn", "online"],
    "Bills": ["electric", "electricity", "supply", "gas", "water", "sewerage", "internet", "broadband",
              "fiber", "fibre", "telecom", "mobile bill", "postpaid", "bill", "utility", "subscription"],
    "Education": ["university", "college", "school", "academy", "institute", "tuition", "fee",
                  "books", "book", "course", "board", "exam", "test", "education", "campus"],
}

_TOKEN = re.compile(r"[a-z]+")


def keyword_predict(text: str) -> str | None:
    """Return the category whose keywords match the most tokens, or None if nothing matches."""
    lowered = text.lower()
    tokens = set(_TOKEN.findall(lowered))
    best, best_hits = None, 0
    for category, words in KEYWORDS.items():
        hits = sum(1 for w in words if (w in tokens if " " not in w else w in lowered))
        if hits > best_hits:
            best, best_hits = category, hits
    return best

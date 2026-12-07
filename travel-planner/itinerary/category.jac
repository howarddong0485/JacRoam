"""One icon and one accent color per item category, shared by itinerary cards and the map."""

glob CATEGORY_ICONS: dict[str, str] = {"activity": "◎", "food": "♨", "stay": "⌂", "transport": "✈", "packing": "✓", "expense": "$"};

"""The icon for a category; unknown categories use the activity icon."""
def:pub categoryIcon(kind: str) -> str {
    return CATEGORY_ICONS.get(kind, "◎");
}

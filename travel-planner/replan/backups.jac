"""Small synthetic inventory. Prices use Roam's existing two-decimal convention.
These are flexible simulated alternatives with realistic sample names, not verified provider availability.
"""
glob CATALOG = {
        "transport": [
            ("shuttle", "Airport shuttle", 2500, 45, 0),
            ("taxi", "Taxi", 5500, 25, 0),
            ("transfer", "Later private transfer", 1500, 60, 30)
        ],
        "stay": [
            ("hotel", "Flexible check-in hotel", 12000, 30, 0),
            ("guesthouse", "Guesthouse", 8000, 30, 30),
            ("central-hotel", "Central hotel", 16000, 20, 0)
        ],
        "food": [
            ("cafe", "Late-hours cafe", 1800, 45, 0),
            ("dinner", "Later dinner", 3500, 60, 30),
            ("takeaway", "Takeaway dinner", 1200, 20, 0)
        ],
        "activity": [
            ("museum", "Indoor museum", 1800, 60, 0),
            ("gallery", "Indoor gallery", 1000, 45, 30),
            ("walk", "Self-guided walk", 0, 30, 0)
        ]
};
def backups_for(item: dict[str, any]) -> list[dict[str, any]] {
    return [
        {
            "id": (item["id"] + ":" + key),
            "item_id": item["id"],
            "title": title,
            "cost_cents": cost,
            "duration_minutes": duration,
            "offset_minutes": offset,
            "source": "mock inventory"
        } for (key, title, cost, duration, offset) in CATALOG.get(item["category"], [])
    ];
}

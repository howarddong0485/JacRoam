"""Overview alert cards from synthetic risks; no model or network calls."""
import from planning.alerts { alert_cards, signature }

glob ITEMS: list[dict[str, any]] = [
    {"id": "walk", "title": "Outdoor garden visit", "date": "2026-12-14", "time": "11:00"},
    {"id": "flight", "title": "Chicago to Boston flight", "date": "2026-12-14", "time": "09:00"},
    {"id": "dinner", "title": "Original dinner", "date": "2026-12-14", "time": "18:00"}];

test "flagged, severe and likely risks come first with readable times and items" {
    risks = [
        {"id": "late", "status": "unresolved", "severity": "high", "summary": "Flight may land late", "node_ids": ["flight", "dinner"]},
        {"id": "rain", "status": "flagged", "severity": "medium", "probability_pct": 90, "summary": "90% chance of rain",
            "node_ids": ["walk"], "rule_id": "weather_exposure", "sources": [{"retrieved_at": "2026-12-06T10:00:00+00:00"}]},
        {"id": "cleared", "status": "cleared", "summary": "Old risk", "node_ids": ["walk"]},
        {"id": "wind", "status": "flagged", "severity": "medium", "probability_pct": 40, "summary": "Strong wind", "node_ids": ["walk"]}];
    cards = alert_cards(risks, ITEMS);
    assert [card["id"] for card in cards] == ["rain", "wind", "late"];
    assert cards[0]["when"] == "Mon, Dec 14 · 11:00" and cards[0]["items"] == "Outdoor garden visit";
    assert cards[2]["when"] == "Mon, Dec 14 · 09:00" and cards[2]["items"] == "Chicago to Boston flight, Original dinner";
    assert ["Likelihood", "90%"] in cards[0]["facts"] and cards[0]["next_step"];
}

test "a dismissed alert comes back only when its evidence is refreshed" {
    risk: dict[str, any] = {"id": "rain", "sources": [{"retrieved_at": "2026-12-06T10:00:00+00:00"}], "evidence": {"checked_at": "2026-12-06T09:00:00+00:00"}};
    first = signature(risk);
    assert first == "rain|2026-12-06T10:00:00+00:00";
    risk["sources"].append({"retrieved_at": "2026-12-07T08:00:00+00:00"});
    assert signature(risk) != first;
    assert signature({"id": "bare"}) == "bare|";
    assert alert_cards([], ITEMS) == [] and alert_cards([{"id": "x", "status": "flagged", "node_ids": ["gone"]}], ITEMS)[0]["when"] == "";
}

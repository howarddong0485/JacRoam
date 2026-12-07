"""Alert cards for the trip overview: detected risks, most urgent first.

Pure functions over the planning state's risks and items, so the overview can
show what is at risk, when, and why without opening Backup plans.
"""
import from datetime { date }
import from planning.risk_details { riskFacts }

glob SEVERITY_RANK: dict[str, int] = {"high": 0, "medium": 1, "low": 2};
glob SHOWN_STATUSES: list[str] = ["flagged", "unresolved"];

def _when(day: str, time: str) -> str {
    try { parsed = date.fromisoformat(day); }
    except (TypeError, ValueError) { return ""; }
    label = parsed.strftime("%a") + ", " + parsed.strftime("%b") + " " + str(parsed.day);
    return label + (" · " + time if time else "");
}

"""A key that changes when the risk's evidence is refreshed, so a dismissed alert returns with new evidence."""
def signature(risk: dict[str, any]) -> str {
    checked = [str(source.get("retrieved_at") or "") for source in risk.get("sources") or []];
    proof = risk.get("evidence") or {};
    if proof.get("checked_at") { checked.append(str(proof["checked_at"])); }
    return str(risk.get("id", "")) + "|" + (max(checked) if checked else "");
}

def _item_time(item: dict[str, any]) -> str {
    return (item.get("date") or "9999") + (item.get("time") or "99:99");
}

def _rank(card: dict[str, any]) -> tuple[int, int, float, str] {
    likely = card["probability_pct"] if isinstance(card["probability_pct"], (int, float)) else -1;
    return (0 if card["status"] == "flagged" else 1, SEVERITY_RANK.get(card["severity"], 3), -likely, card["sort_time"]);
}

"""Flagged and unresolved risks as overview cards, sorted by status, severity, likelihood and time."""
def alert_cards(risks: list[dict[str, any]], items: list[dict[str, any]]) -> list[dict[str, any]] {
    by_id = {item["id"]: item for item in items};
    titles = {item["id"]: item["title"] for item in items};
    cards: list[dict[str, any]] = [];
    for risk in risks {
        if risk.get("status") not in SHOWN_STATUSES { continue; }
        affected = [by_id[key] for key in (risk.get("node_ids") or []) if key in by_id];
        affected = sorted(affected, key=_item_time);
        first = affected[0] if affected else {"date": "", "time": ""};
        cards.append({"id": str(risk.get("id", "")), "signature": signature(risk), "summary": risk.get("summary") or "A risk was detected",
            "status": risk["status"], "category": risk.get("category") or risk.get("rule_id") or "",
            "severity": risk.get("severity") or "", "probability_pct": risk.get("probability_pct"),
            "when": _when(first.get("date", ""), first.get("time", "")), "sort_time": _item_time(first),
            "items": ", ".join([item["title"] for item in affected]), "facts": riskFacts(risk, titles),
            "next_step": risk.get("mitigation") or "Compare alternatives before you change anything."});
    }
    return sorted(cards, key=_rank);
}

"""Readable risk facts for the Backup plans risk panel: severity, rule, affected items, likelihood and evidence state."""

glob SEVERITY_LABELS: dict[str, str] = {"high": "High", "medium": "Medium", "low": "Low"};
glob RULE_LABELS: dict[str, str] = {"tight_connection": "Tight connection", "weather_exposure": "Weather exposure",
    "long_drive": "Long drive", "opening_hours": "Opening hours", "booking_terms": "Booking terms",
    "traveler_report": "Traveler report"};

"""Label and value rows in display order. `titles` maps itinerary item IDs to their titles."""
def:pub riskFacts(risk: dict[str, any], titles: dict[str, str]) -> list[list[str]] {
    rows = [["Severity", SEVERITY_LABELS.get(risk.get("severity") or "", "Not rated")]];
    rule = risk.get("rule_id") or "";
    rows.append(["Rule", (RULE_LABELS.get(rule, rule.replace("_", " ")) + " (" + rule + ")") if rule else "Not recorded"]);
    ids = risk.get("node_ids") or [];
    rows.append(["Affected items", ", ".join([titles.get(key, "Removed itinerary item") for key in ids]) if ids else "None recorded"]);
    if risk.get("probability_pct") is not None { rows.append(["Likelihood", str(risk["probability_pct"]) + "%"]); }
    rows.append(["Evidence", evidenceState(risk)]);
    return rows;
}

def:pub evidenceState(risk: dict[str, any]) -> str {
    if risk.get("source") == "traveler_report" {
        if risk.get("status") == "flagged" { return "Reported by you, still current"; }
        proof = risk.get("evidence") or {};
        if not (proof.get("source") and proof.get("checked_at") and proof.get("expires_at")) {
            return "Missing: your report has no source or check time recorded";
        }
        return "Your report has expired; report it again";
    }
    sources = risk.get("sources") or [];
    stale = len([source for source in sources if not source.get("current")]);
    if not sources { return "Missing: no supporting source is recorded"; }
    if stale { return str(stale) + " of " + str(len(sources)) + " sources need refreshing"; }
    return "Source is current" if len(sources) == 1 else "All " + str(len(sources)) + " sources are current";
}

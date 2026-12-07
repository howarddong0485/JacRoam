"""Places an assistant reply recommends, as suggestion cards.

A recommended place is a list item that starts with its name in bold, the
format the assistant is asked to use. Hours and prices are taken only from
the reply's own words; anything not written there stays unknown.
"""
import re;
import from assistant.links { blocks, safe_url }

glob MAX_PLACES = 6;
glob HOURS = re.compile(r"\b(?:[Oo]pens?|[Oo]pen from|[Hh]ours?:?)\s+(?:at\s+)?(\d{1,2}(?::\d{2})?\s?(?:a\.?m\.?|p\.?m\.?)?(?:\s?(?:–|-|to)\s?\d{1,2}(?::\d{2})?\s?(?:a\.?m\.?|p\.?m\.?))?)");
glob PRICE = re.compile(r"(?:US)?\$\s?\d[\d,]*(?:\.\d{2})?(?:\s(?:per|a|each)\s[a-z]+(?:\s[a-z]+)?)?|\bfree\b(?:\sfor\s[a-z ]{3,30})?", re.IGNORECASE);
glob LEADING = " ,;:—–-()";
# A sentence ends at ". " unless the period follows a word that comes before a name ("St. Paul", "Mt. Auburn"),
# an initial ("U.S.") or is followed by a number ("Ste. 200").
glob NAME_PREFIXES = ["St", "Mt", "Ft", "Dr", "No", "Ste", "Apt"];
glob DETAIL_END = re.compile(r"\s[—–]\s|" + "".join(["(?<!\\b" + word + ")" for word in NAME_PREFIXES]) + r"(?<!\b[A-Z])\.\s(?!\d)");
# Bold words that introduce a note rather than name a place ("**Tip**: book ahead").
glob LABELS = ["tip", "tips", "pro tip", "note", "notes", "caveat", "warning", "important", "reminder", "heads up", "bonus",
    "why", "why go", "when to go", "getting there", "best for", "budget", "cost", "price", "prices", "hours", "address", "booking", "tickets"];

def _source_for(name: str, sources: any) -> str {
    for source in (sources if isinstance(sources, list) else []) {
        title = source.get("title") if isinstance(source, dict) else "";
        # Only an https link to an ordinary host name, the same rule as links in the reply.
        url = safe_url(source.get("url")) if isinstance(source, dict) else "";
        if isinstance(title, str) and name.lower() in title.lower() and url { return url; }
    }
    return "";
}

"""Suggestion cards: name, detail (address or area first), hours and price when written, and a link."""
def place_suggestions(text: any, sources: any = None) -> list[dict[str, str]] {
    found: list[dict[str, str]] = []; names: list[str] = [];
    for block in blocks(text, sources) {
        if block["kind"] not in ["ul", "ol"] { continue; }
        for line in block["lines"] {
            if not line or not line[0].get("bold") { continue; }
            raw = line[0]["text"].strip();
            # A bold label such as "**Tip:**" introduces a note, not a place.
            following = "".join([part["text"] for part in line[1:]]).lstrip();
            if raw.endswith(":") or (following.startswith(":") and raw.lower() in LABELS) { continue; }
            name = raw;
            if not name or len(name) > 80 or name.lower() in names { continue; }
            rest = "".join([part["text"] for part in line[1:]]).strip().lstrip(LEADING).strip();
            links = [part["url"] for part in line if part.get("url")];
            hours = HOURS.search(rest); price = PRICE.search(rest);
            detail = DETAIL_END.split(rest, maxsplit=1)[0].strip();
            if not re.search(r"\b(?:" + "|".join(NAME_PREFIXES) + r"|[A-Z])\.$", detail) { detail = detail.rstrip("."); }
            names.append(name.lower());
            found.append({"name": name, "detail": detail[:140], "hours": hours[1].strip() if hours else "",
                "price": price[0].strip() if price else "", "url": links[0] if links else _source_for(name, sources)});
            if len(found) >= MAX_PLACES { return found; }
        }
    }
    return found;
}

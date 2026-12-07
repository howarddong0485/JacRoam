"""Place suggestion cards from synthetic assistant replies; no model or network calls."""
import from assistant.places { place_suggestions }

glob REPLY: str = "For **Monday, December 14**, rain is likely. Best fits for your morning:\n"
    + "- **Museum of Science**, 1 Science Park — Opens at **9:00 a.m.** and has hands-on exhibits. Admission is listed as **$33 per adult**.\n"
    + "- **Museum of Fine Arts (MFA)**, 465 Huntington Avenue — Opens at 10:00 a.m. ([mfa.org](https://www.mfa.org/visit?utm_source=openai))\n"
    + "- **Isabella Stewart Gardner Museum**: 25 Evans Way. Children 17 and under free.\n"
    + "- **One important pet caveat:** these museums mention service dogs only.\n"
    + "- Ordinary bullet without a bold name\n\n**Museum of Science** is my pick.";

test "list items that start with a bold name become place cards with written facts only" {
    places = place_suggestions(REPLY, [{"title": "Hours and Pricing | Museum of Science", "url": "https://www.mos.org/visit/hours"}]);
    assert [place["name"] for place in places] == ["Museum of Science", "Museum of Fine Arts (MFA)", "Isabella Stewart Gardner Museum"];
    science = places[0];
    assert science["detail"] == "1 Science Park" and science["hours"] == "9:00 a.m." and science["price"] == "$33 per adult";
    assert science["url"] == "https://www.mos.org/visit/hours";
    assert places[1]["detail"] == "465 Huntington Avenue" and places[1]["hours"] == "10:00 a.m." and places[1]["url"].startswith("https://www.mfa.org/");
    assert places[1]["price"] == "";
    assert places[2]["detail"] == "25 Evans Way" and places[2]["hours"] == "" and places[2]["price"].lower().startswith("free");
}

test "no list, no bold names or unsafe text gives no cards and never more than six" {
    assert place_suggestions("Plain answer with **bold** text.") == [] and place_suggestions("") == [] and place_suggestions(None) == [];
    many = "\n".join(["- **Place " + str(index) + "**, Street " + str(index) for index in range(9)]);
    assert len(place_suggestions(many)) == 6;
    unsafe = place_suggestions("- **<img src=x>**, [run](javascript:alert(1))");
    assert unsafe[0]["name"] == "<img src=x>" and unsafe[0]["url"] == "";
    tricky = place_suggestions("- **Harbor Museum**, Pier 1", [{"title": "Harbor Museum tickets", "url": "https://venue.example@other.example/page"},
        {"title": "Harbor Museum", "url": "javascript:alert(1)"}]);
    assert tricky[0]["url"] == "";
}

test "address abbreviations stay in the detail and bold labels followed by a colon are skipped" {
    places = place_suggestions("- **Cathedral Café**, 123 St. Paul Street — great pastries. Open 8am\n- **Summit View** — 4 Mt. Washington Rd. Busy at sunset.\n- **Tip**: book timed tickets\n- **Note** : arrive early\n- **Getting there**: take the T");
    assert [place["name"] for place in places] == ["Cathedral Café", "Summit View"];
    assert places[0]["detail"] == "123 St. Paul Street";
    assert places[1]["detail"] == "4 Mt. Washington Rd";
    assert place_suggestions("- **Harbor Office**, 10 Main St. Ste. 200, Boston. Opens 9am")[0]["detail"] == "10 Main St. Ste. 200, Boston";
}

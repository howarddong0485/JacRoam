"""Place photos for card and map thumbnails; local database only."""
import from tests.workspace_fixture { TEST_WORKSPACE }
import os;
import tempfile;
import unittest;
import from unittest.mock { patch }
import server.main as service;
import from itinerary.category { categoryIcon }

test "only current photos for the trip's own places are returned for thumbnails" {
    with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"TRAVEL_DB_PATH": os.path.join(directory, "trip.sqlite3")}) {
        trip = service.save_trip(TEST_WORKSPACE, "Photos", "Boston", "2027-01-01", "2027-01-03", "USD", "").id;
        other = service.save_trip(TEST_WORKSPACE, "Other", "Boston", "2027-01-01", "2027-01-03", "USD", "").id;
        museum = service.save_item(TEST_WORKSPACE, trip, "Museum", "activity", "2027-01-01", "10:00", "1 Science Park").id;
        plain = service.save_item(TEST_WORKSPACE, trip, "Walk", "activity", "2027-01-01", "12:00", "Boston Common").id;
        away = service.save_item(TEST_WORKSPACE, other, "Cafe", "food", "2027-01-01", "09:00", "Main St").id;
        assert service.trip_place_photos(TEST_WORKSPACE, trip) == {};
        photo = {"latitude": None, "longitude": None, "photo_url": "https://example.org/museum.jpg", "photo_source": "Museum press kit"};
        service.save_place_details(TEST_WORKSPACE, trip, museum, "1 Science Park", 0, photo);
        service.save_place_details(TEST_WORKSPACE, trip, plain, "Boston Common", 0, {**photo, "photo_url": "", "photo_source": ""});
        service.save_place_details(TEST_WORKSPACE, other, away, "Main St", 0, {**photo, "photo_url": "https://example.org/cafe.jpg"});
        assert service.trip_place_photos(TEST_WORKSPACE, trip) == {museum: {"url": "https://example.org/museum.jpg", "source": "Museum press kit"}};
        # A photo saved for an old address is not shown after the address changes.
        service.save_item(TEST_WORKSPACE, trip, "Museum", "activity", "2027-01-01", "10:00", "Museum of Fine Arts", item_id=museum);
        assert service.trip_place_photos(TEST_WORKSPACE, trip) == {};
        with unittest.TestCase().assertRaises(Exception) { service.trip_place_photos("another-workspace-key-0000000000000000", trip); }
    }
}

test "every category has its own icon" {
    icons = [categoryIcon(kind) for kind in ["activity", "food", "stay", "transport", "packing", "expense"]];
    assert len(set(icons)) == 6 and categoryIcon("unknown") == categoryIcon("activity");
}

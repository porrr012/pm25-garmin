import Toybox.Lang;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Time;

// The cached reading. A failed fetch never overwrites it.
(:glance)
module Reading {
    const STALE_SECS = 7200;      // older than 2 h: dim the number and the chart
    const RETRY_SECS = 300;       // after a failed fetch, wait 5 min before a page tries again

    function load() as Dictionary? {
        return Storage.getValue("reading");
    }

    function age(r as Dictionary) as Number {
        return Time.now().value() - r["t"];
    }

    function isStale(r as Dictionary) as Boolean {
        return age(r) > STALE_SECS;
    }

    // Called with the parsed result (a dictionary, or null on any failure).
    // Only a successful result is saved, so a failure keeps the old reading.
    // The district list for the other pages is kept apart (see Districts), so
    // the glance, which only loads "reading", stays small.
    function apply(result as Dictionary?) as Void {
        if (result == null) {
            return;
        }
        // In "Current location" mode the request may have used the phone's
        // weather location (the background cannot save it, so it is saved
        // here): it becomes the current location.
        var atw = result["atw"];
        result.remove("atw");
        var main = Storage.getValue("main");
        if (atw != null && main instanceof Dictionary && "gps".equals(main["mode"])) {
            Storage.setValue("main", {"mode" => "gps", "lat" => result["at"][0], "lng" => result["at"][1], "when" => atw});
        }
        // A reply for a place the user has since moved away from.
        if (!isForMain(result)) {
            result["moved"] = true;
        }
        Storage.setValue("reading", result);
    }

    // After the main location changed: mark the saved reading as belonging to
    // another place (or unmark it when the user goes back). The values stay,
    // and the glance can tell from the "reading" key alone.
    function markMoved() as Void {
        var r = load();
        if (r == null) {
            return;
        }
        if (isForMain(r)) {
            r.remove("moved");
        } else {
            r["moved"] = true;
        }
        Storage.setValue("reading", r);
    }

    // True if the reading was fetched for the current main location: the
    // same district id, or the same point. A reading saved before "at"
    // existed is taken as a match, and so is one an earlier version fetched
    // for a district's centre, while that centre is still saved.
    function isForMain(r as Dictionary) as Boolean {
        var at = r["at"];
        var id = Where.districtId();
        if (at instanceof Number || at instanceof Long) {
            return id != null && at == id;
        }
        if (!(at instanceof Array) || at[0] == null || at[1] == null) {
            return true;
        }
        var c = Where.coords();
        if (id != null && (Storage.getValue("main") as Dictionary)["lat"] == null) {
            return false;
        }
        return c[0] != null && c[1] != null
            && (at[0] - c[0]).abs() < 0.001 && (at[1] - c[1]).abs() < 0.001;
    }

    // The main location's name: the chosen district, otherwise the district
    // GISTDA placed the reading in, otherwise "Current location" while a GPS
    // place has no reading, otherwise the default from the settings.
    function placeName(r as Dictionary?) as String {
        var main = Storage.getValue("main");
        if (main instanceof Dictionary && "district".equals(main["mode"]) && main["name"] != null) {
            return main["name"];
        }
        if (r != null && r["place"] != null && isForMain(r)) {
            return r["place"];
        }
        if (main instanceof Dictionary && "gps".equals(main["mode"])) {
            return "Current location";
        }
        var p = Application.Properties.getValue("place");
        return p != null ? p : "";
    }

    // Favourite district ids, in the user's order (up to 5).
    function favIds() as Array {
        var f = Storage.getValue("favs");
        return f instanceof Array ? f : [];
    }

    // For the detail screen: the time of the last successful reading.
    // A failed fetch leaves this time unchanged.
    function status(r as Dictionary?) as String {
        if (r == null) {
            return "No data yet";
        }
        return "Last updated " + shortStatus(r);
    }

    // For the glance: just the time of the last successful reading, with no
    // offline or old wording. A failed fetch leaves this time unchanged.
    function shortStatus(r as Dictionary?) as String {
        if (r == null || r["hm"] == null) {
            return "";
        }
        return r["hm"];
    }
}

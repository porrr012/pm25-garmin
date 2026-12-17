import Toybox.Lang;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Time;

// The cached reading. A failed fetch never overwrites it.
(:glance)
module Reading {
    const STALE_SECS = 7200;      // older than 2 h: dim the number and the chart
    const REFRESH_SECS = 1800;    // last fetch over 30 min ago when a page opens: fetch now
    const RETRY_SECS = 300;       // after a failed fetch, wait 5 min before a page tries again

    function load() as Dictionary? {
        return Storage.getValue("reading");
    }

    function age(r as Dictionary) as Number {
        return Time.now().value() - r["t"];
    }

    // Seconds since the last successful fetch. A reading saved before "ft"
    // existed falls back to the reading's own age.
    function sinceFetch(r as Dictionary) as Number {
        var ft = r["ft"];
        return ft != null ? Time.now().value() - ft : age(r);
    }

    function isStale(r as Dictionary) as Boolean {
        return age(r) > STALE_SECS;
    }

    // Called with the parsed result (a dictionary, or null on any failure).
    // Only a successful result is saved, so a failure keeps the old reading.
    // Favourites, the ranking and the district list are kept under their own
    // keys, so the glance, which only loads "reading", stays small.
    function apply(result as Dictionary?) as Void {
        if (result == null) {
            return;
        }
        Storage.setValue("favValues", {"f" => result["f"], "hm" => result["dhm"]});
        if (result["rk"] != null) {
            Storage.setValue("rank", {"p" => result["pv"], "r" => result["rk"], "hm" => result["dhm"]});
        }
        if (result["d"] != null) {
            Storage.setValue("districts", result["d"]);
            Storage.setValue("districtsPv", result["pvId"]);
        }
        var keys = ["f", "rk", "dhm", "d", "pv", "pvId"];
        for (var i = 0; i < keys.size(); i++) {
            result.remove(keys[i]);
        }
        Storage.setValue("reading", result);
    }

    // The main location's name: the chosen district, otherwise the district
    // GISTDA placed the reading in, otherwise the default from the settings.
    function placeName(r as Dictionary?) as String {
        var main = Storage.getValue("main");
        if (main instanceof Dictionary && "district".equals(main["mode"]) && main["name"] != null) {
            return main["name"];
        }
        if (r != null && r["place"] != null) {
            return r["place"];
        }
        var p = Application.Properties.getValue("place");
        return p != null ? p : "";
    }

    // Favourite district ids, in the user's order (up to 5).
    function favIds() as Array {
        var f = Storage.getValue("favs");
        return f instanceof Array ? f : [];
    }

    // {"f" => [[id, name, value, avg], ...], "hm" => "HH:MM"} from the last good fetch.
    // "f" holds only the favourites found in the main location's province.
    function favValues() as Dictionary? {
        return Storage.getValue("favValues");
    }

    // {"p" => province, "r" => [[name, value] x 4, highest first], "hm" => "HH:MM"}.
    function rank() as Dictionary? {
        return Storage.getValue("rank");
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

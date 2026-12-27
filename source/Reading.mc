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
        // In "Current location" mode the request may have used the phone's
        // weather location (the background cannot save it, so it is saved
        // here): it becomes the current location.
        var atw = result["atw"];
        result.remove("atw");
        var main = Storage.getValue("main");
        // A district picked offline: its centre was looked up for this fetch.
        var aid = result["aid"];
        result.remove("aid");
        if (aid != null) {
            var at = result["at"];
            rememberCentre(aid, at);
            if (main instanceof Dictionary && "district".equals(main["mode"]) && main["id"] == aid && main["lat"] == null) {
                main["lat"] = at[0];
                main["lng"] = at[1];
                Storage.setValue("main", main);
            }
        }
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

    // True if the reading was fetched for the current main location. A reading
    // saved before "at" existed is taken as a match.
    function isForMain(r as Dictionary) as Boolean {
        var at = r["at"];
        if (!(at instanceof Array) || at[0] == null || at[1] == null) {
            return true;
        }
        var c = Where.coords();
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

    // Centres of districts used before, newest last: [[id, lat, lng], ...],
    // up to 10. Picking one of them again needs no lookup.
    function knownCentre(id) as Array? {
        var a = Storage.getValue("centres");
        if (a instanceof Array) {
            for (var i = 0; i < a.size(); i++) {
                var e = a[i] as Array;
                if (e[0] == id) {
                    return [e[1], e[2]];
                }
            }
        }
        return null;
    }

    function rememberCentre(id, c as Array) as Void {
        var a = Storage.getValue("centres");
        var out = [];
        if (a instanceof Array) {
            for (var i = 0; i < a.size(); i++) {
                var e = a[i] as Array;
                if (e[0] != id) {
                    out.add(e);
                }
            }
        }
        out.add([id, c[0], c[1]]);
        if (out.size() > 10) {
            out = out.slice(out.size() - 10, null);
        }
        Storage.setValue("centres", out);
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

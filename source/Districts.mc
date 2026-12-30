import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Every district in the main location's province, from GISTDA's
// /admin/current/amphoes. It feeds the Favourites and Ranking pages and the
// district pickers in Settings. Fetched only by the pages, never by the
// background service, which keeps the background to one small request.
// Saved under "dv":
//   {"pv" => province id, "p" => province name, "t" => reading time (epoch),
//    "hm" => "HH:MM", "a" => [[id, name, value, 24 h avg], ...]}
module Districts {

    var busy as Boolean = false;
    var lastTry as Number = 0;
    // Asked for while the main reading was being fetched: fetch once it is in.
    var want as Boolean = false;
    // START: fetch after the main reading even if the saved list is current.
    var force as Boolean = false;

    function load() as Dictionary? {
        var dv = Storage.getValue("dv");
        return dv instanceof Dictionary ? dv : null;
    }

    // The saved list, only if it is for the main location's province. Right
    // after the main location changes the province is not known until its
    // reading comes in, so nothing is shown rather than another place's values.
    function current() as Dictionary? {
        var dv = load();
        var r = Reading.load();
        if (dv == null || r == null || r["pvId"] == null || !Reading.isForMain(r)
                || dv["pv"] != r["pvId"]) {
            return null;
        }
        return dv;
    }

    // True if the saved list is missing, for another province, or older than
    // the hour GISTDA should have published by now (see Schedule).
    function due() as Boolean {
        var r = Reading.load();
        var dv = load();
        return dv == null || r == null || dv["pv"] != r["pvId"] || dv["t"] < Schedule.expectedHour();
    }

    // Called when the Favourites or Ranking page opens (either can come
    // straight after the main page: DOWN to one, UP round to the other).
    // Waits for a main fetch in progress, which may change the province;
    // after a failure, waits Reading.RETRY_SECS before trying again.
    function ifNeeded() as Void {
        if (Refresh.busy || Refresh.pending) {
            want = true;
            return;
        }
        if (!busy && due() && Time.now().value() - lastTry > Reading.RETRY_SECS) {
            fetch();
        }
    }

    // After a main fetch (good is false if it failed).
    function afterMain(good as Boolean) as Void {
        var f = force;
        var w = want;
        force = false;
        want = false;
        if (good && f) {
            fetch();
        } else if (w) {
            ifNeeded();
        }
    }

    function fetch() as Void {
        if (busy) {
            return;
        }
        var r = Reading.load();
        if (r == null || r["pvId"] == null || !Reading.isForMain(r)) {
            return;
        }
        lastTry = Time.now().value();
        if (!Fetcher.online()) {
            return;
        }
        busy = true;
        Communications.makeWebRequest(Api.BASE + "/admin/current/amphoes", {"pv_idn" => r["pvId"].toString(), "pollutant" => "pm25"},
            Fetcher.options(), new Lang.Method(Districts, :onReply) as Method);
        WatchUi.requestUpdate();
    }

    // A failed reply leaves the saved list as it was.
    function onReply(code as Number, body as Dictionary or String or Null) as Void {
        busy = false;
        var dv = parse(code, body);
        if (dv != null) {
            Storage.setValue("dv", dv);
        }
        WatchUi.requestUpdate();
    }

    // True while the pages should say "Loading..." or "Refreshing...".
    function waiting() as Boolean {
        return (busy && Time.now().value() - lastTry < Refresh.SLOW_SECS) || ((want || force) && Refresh.busy);
    }

    function parse(code as Number, body) as Dictionary? {
        if (code != 200 || !(body instanceof Dictionary)) {
            return null;
        }
        var d = body["data"];
        if (!(d instanceof Dictionary) || !(d["amphoes"] instanceof Array)) {
            return null;
        }
        var src = d["source"];
        var stamp = src instanceof Dictionary ? src["latestDatetime"] : null;
        var t = Fetcher.parseThai(stamp);
        var pv = Fetcher.toId(d["provinceId"]);
        if (t == null || pv == null) {
            return null;
        }
        var a = d["amphoes"] as Array;
        var out = [];
        for (var i = 0; i < a.size(); i++) {
            var x = a[i];
            if (!(x instanceof Dictionary)) {
                continue;
            }
            var id = Fetcher.toId(x["amphoeId"]);
            var v = Fetcher.num(x["value"]);
            if (id != null && v != null && x["amphoeNameEn"] instanceof String) {
                out.add([id, x["amphoeNameEn"], v, Fetcher.num(x["avg24h"])]);
            }
        }
        if (out.size() == 0) {
            return null;
        }
        return {"pv" => pv, "p" => d["provinceNameEn"], "t" => t,
                "hm" => (stamp as String).substring(11, 16), "a" => out};
    }

    // The favourites found in the list, in the user's order: [id, name, value, avg].
    function favRows(dv as Dictionary) as Array {
        var out = [];
        var a = dv["a"] as Array;
        var ids = Reading.favIds();
        for (var k = 0; k < ids.size(); k++) {
            for (var i = 0; i < a.size(); i++) {
                if (a[i][0] == ids[k]) {
                    out.add(a[i]);
                    break;
                }
            }
        }
        return out;
    }

    // The two highest and two lowest districts, highest first: [name, value] x 4,
    // or null with fewer than four.
    function rank(dv as Dictionary) as Array? {
        var hi1 = null;
        var hi2 = null;
        var lo1 = null;
        var lo2 = null;
        var a = dv["a"] as Array;
        for (var i = 0; i < a.size(); i++) {
            var row = [a[i][1], a[i][2]];
            var v = row[1];
            if (hi1 == null || v > hi1[1]) {
                hi2 = hi1;
                hi1 = row;
            } else if (hi2 == null || v > hi2[1]) {
                hi2 = row;
            }
            if (lo1 == null || v < lo1[1]) {
                lo2 = lo1;
                lo1 = row;
            } else if (lo2 == null || v < lo2[1]) {
                lo2 = row;
            }
        }
        return a.size() >= 4 ? [hi1, hi2, lo2, lo1] : null;
    }

    // [id, name] for the pickers, from the saved list (any province).
    function names() as Array? {
        var dv = load();
        if (dv == null) {
            return null;
        }
        var a = dv["a"] as Array;
        var out = [];
        for (var i = 0; i < a.size(); i++) {
            out.add([a[i][0], a[i][1]]);
        }
        return out;
    }

    // Storage keys from before the official API: removed once.
    function migrate() as Void {
        var old = ["favValues", "rank", "districts", "districtsPv", "centres"];
        for (var i = 0; i < old.size(); i++) {
            if (Storage.getValue(old[i]) != null) {
                Storage.deleteValue(old[i]);
            }
        }
    }
}

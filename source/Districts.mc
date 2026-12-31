import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// District lists from GISTDA's /admin/current/amphoes (one province per
// request), fetched only by the pages, never by the background service,
// which keeps the background to one small request.
// Saved:
//   "dv": every district in the main location's province, for Ranking, the
//     main location picker and the favourites there:
//     {"pv" => province id, "p" => province name, "t" => reading time (epoch),
//      "hm" => "HH:MM", "a" => [[id, name, value, 24 h avg], ...]}
//   "fo": the favourites' latest rows from any province's list, so favourites
//     work wherever the main location is: [[id, name, value, avg, t, hm], ...]
//   "pvs": every province, [[id, name], ...] by name, for the favourites
//     picker; fetched once (/admin/provinces).
//   "dn" + province id: that province's district names, [[id, name], ...] by
//     name, for the favourites picker, so it opens at once and offline; kept
//     and the main location's "Choose manually", kept for the 6 provinces
//     opened most recently ("dnl", newest first): favourites span at most 5
//     provinces, plus one to look at another.
// A district id's first two digits are its province id.
module Districts {

    var busy as Boolean = false;
    var lastTry as Number = 0;
    // Asked for while the main reading was being fetched: fetch once it is in.
    var want as Boolean = false;
    // START: fetch after the main reading even if the saved list is current.
    var force as Boolean = false;
    // The Favourites page is open (or START): fetch favourites in other
    // provinces after the main province's list.
    var wantFavs as Boolean = false;
    // The request in flight: :dv, :fav, :pick or :pvs, and its province.
    var job = null;
    var jobPv = null;
    // A picker list asked for while another request was running.
    var pickWant = null;
    // The last picker list (parsed like "dv"), and when each province's list
    // was last asked for (so a district missing from GISTDA's list, or a
    // failed request, does not repeat within RETRY_SECS).
    var pick as Dictionary? = null;
    var tried as Dictionary = {};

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
    function ifNeeded(favs as Boolean) as Void {
        if (favs) {
            wantFavs = true;
        }
        if (Refresh.busy || Refresh.pending) {
            want = true;
            return;
        }
        if (!busy && due() && Time.now().value() - lastTry > Reading.RETRY_SECS) {
            fetch();
        } else {
            next();
        }
    }

    // The next request after one ends: a picker list waiting, then
    // favourites in other provinces.
    function next() as Void {
        if (busy) {
            return;
        }
        if (pickWant != null) {
            var pv = pickWant;
            pickWant = null;
            fetchPick(pv);
            return;
        }
        if (wantFavs) {
            var pv = otherDue();
            if (pv != null) {
                ask(pv, :fav);
            } else {
                wantFavs = false;
            }
        }
    }

    // After a main fetch (good is false if it failed).
    function afterMain(good as Boolean) as Void {
        var f = force;
        var w = want;
        force = false;
        want = false;
        if (good && f) {
            wantFavs = true;
            fetch();
        } else if (w) {
            ifNeeded(false);
        } else {
            next();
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
        ask(r["pvId"], :dv);
    }

    // A province's list for the favourites picker: the saved one if it is
    // that province, else fetched (Settings.loaded opens the picker).
    function fetchPick(pv as Number) as Void {
        if (busy) {
            pickWant = pv;
        } else if (!ask(pv, :pick)) {
            Settings.loaded(false);
        }
    }

    function fetchProvinces() as Void {
        if (busy || !Fetcher.online()) {
            Settings.loaded(false);
            return;
        }
        busy = true;
        job = :pvs;
        lastTry = Time.now().value();
        Communications.makeWebRequest(Api.BASE + "/admin/provinces", {"country_code" => "THA"},
            Fetcher.options(), new Lang.Method(Districts, :onReply) as Method);
    }

    // Requests a province's list; false if it could not be sent.
    function ask(pv as Number, j) as Boolean {
        tried[pv] = Time.now().value();
        if (busy || !Fetcher.online()) {
            return false;
        }
        busy = true;
        job = j;
        jobPv = pv;
        if (j != :dv) {
            lastTry = Time.now().value();
        }
        Communications.makeWebRequest(Api.BASE + "/admin/current/amphoes", {"pv_idn" => pv.toString(), "pollutant" => "pm25"},
            Fetcher.options(), new Lang.Method(Districts, :onReply) as Method);
        WatchUi.requestUpdate();
        return true;
    }

    // A failed reply leaves everything saved as it was.
    function onReply(code as Number, body as Dictionary or String or Null) as Void {
        busy = false;
        var j = job;
        job = null;
        if (j == :pvs) {
            var list = parseProvinces(code, body);
            if (list != null) {
                Storage.setValue("pvs", list);
            }
            Settings.loaded(list != null);
        } else {
            var dv = parse(code, body);
            if (dv != null && dv["pv"] != jobPv) {
                dv = null;
            }
            if (dv != null) {
                if (j == :dv) {
                    Storage.setValue("dv", dv);
                }
                keep(dv);
            }
            if (j == :pick) {
                pick = dv;
                if (dv != null) {
                    saveNames(dv);
                }
                Settings.loaded(dv != null);
            }
        }
        next();
        WatchUi.requestUpdate();
    }

    function parseProvinces(code as Number, body) as Array? {
        if (code != 200 || !(body instanceof Dictionary) || !(body["data"] instanceof Dictionary)) {
            return null;
        }
        var a = (body["data"] as Dictionary)["provinces"];
        if (!(a instanceof Array)) {
            return null;
        }
        var out = [];
        for (var i = 0; i < a.size(); i++) {
            var x = a[i];
            if (x instanceof Dictionary && x["provinceNameEn"] instanceof String) {
                var id = Fetcher.toId(x["provinceId"]);
                if (id != null) {
                    out.add([id, x["provinceNameEn"]]);
                }
            }
        }
        return out.size() > 0 ? Settings.sortByName(out) : null;
    }

    // True while the pages should say "Loading..." or "Refreshing...".
    function waiting() as Boolean {
        return (busy && job != :pvs && job != :pick && Time.now().value() - lastTry < Refresh.SLOW_SECS)
            || ((want || force) && Refresh.busy);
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

    const NAME_LISTS = 6;

    // The saved district names of a province, or null.
    function names(pv as Number) as Array? {
        var n = Storage.getValue("dn" + pv);
        return n instanceof Array ? n : null;
    }

    function saveNames(dv as Dictionary) as Void {
        var pv = dv["pv"] as Number;
        var a = dv["a"] as Array;
        var list = [];
        for (var i = 0; i < a.size(); i++) {
            list.add([a[i][0], a[i][1]]);
        }
        Storage.setValue("dn" + pv, Settings.sortByName(list));
        used(pv);
    }

    // Marks a province's names as just opened; drops the oldest past six.
    function used(pv as Number) as Void {
        var l = Storage.getValue("dnl");
        var order = l instanceof Array ? l : [];
        order.remove(pv);
        order = [pv].addAll(order);
        while (order.size() > NAME_LISTS) {
            Storage.deleteValue("dn" + order[order.size() - 1]);
            order = order.slice(0, order.size() - 1);
        }
        Storage.setValue("dnl", order);
    }

    function loadFo() as Array {
        var fo = Storage.getValue("fo");
        return fo instanceof Array ? fo : [];
    }

    // Saves the favourites' rows from a province's list.
    function keep(dv as Dictionary) as Void {
        if (dv["t"] == null) {
            return;   // names only: no values to keep
        }
        var ids = Reading.favIds();
        var fo = loadFo();
        var a = dv["a"] as Array;
        var changed = false;
        for (var i = 0; i < a.size(); i++) {
            var id = a[i][0];
            if (ids.indexOf(id) < 0) {
                continue;
            }
            for (var k = fo.size() - 1; k >= 0; k--) {
                if (fo[k][0] == id) {
                    fo.remove(fo[k]);
                }
            }
            fo.add([id, a[i][1], a[i][2], a[i][3], dv["t"], dv["hm"]]);
            changed = true;
        }
        if (changed) {
            Storage.setValue("fo", fo);
        }
    }

    // Drops rows of districts that are no longer favourites.
    function prune() as Void {
        var ids = Reading.favIds();
        var fo = loadFo();
        var out = [];
        for (var k = 0; k < fo.size(); k++) {
            if (ids.indexOf(fo[k][0]) >= 0) {
                out.add(fo[k]);
            }
        }
        Storage.setValue("fo", out);
    }

    // The favourites with a reading, in the user's order:
    // [id, name, value, avg, t, hm], the newer of the saved row and the
    // main province's list.
    function favRows() as Array {
        var out = [];
        var ids = Reading.favIds();
        var fo = loadFo();
        var dv = load();
        for (var k = 0; k < ids.size(); k++) {
            var best = null;
            for (var i = 0; i < fo.size(); i++) {
                if (fo[i][0] == ids[k]) {
                    best = fo[i];
                }
            }
            if (dv != null) {
                var a = dv["a"] as Array;
                for (var i = 0; i < a.size(); i++) {
                    if (a[i][0] == ids[k] && (best == null || dv["t"] > best[4])) {
                        best = [a[i][0], a[i][1], a[i][2], a[i][3], dv["t"], dv["hm"]];
                    }
                }
            }
            if (best != null) {
                out.add(best);
            }
        }
        return out;
    }

    // A province outside the main one whose favourites have no row, or one
    // older than the hour GISTDA should have, or null. Waits for the main
    // reading (it gives the main province) and RETRY_SECS per province.
    function otherDue() {
        var r = Reading.load();
        if (r == null || r["pvId"] == null || !Reading.isForMain(r)) {
            return null;
        }
        var ids = Reading.favIds();
        var fo = loadFo();
        var hour = Schedule.expectedHour();
        var now = Time.now().value();
        for (var k = 0; k < ids.size(); k++) {
            var pv = ids[k] / 100;
            if (pv == r["pvId"] || (tried[pv] != null && now - tried[pv] < Reading.RETRY_SECS)) {
                continue;
            }
            var row = null;
            for (var i = 0; i < fo.size(); i++) {
                if (fo[i][0] == ids[k]) {
                    row = fo[i];
                }
            }
            if (row == null || row[4] < hour) {
                return pv;
            }
        }
        return null;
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

    // [id, name] for the main location picker, from the saved list.
    function mainNames() as Array? {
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

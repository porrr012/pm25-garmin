import Toybox.Lang;
import Toybox.Communications;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Time;

// One request to GISTDA, shared by the background service and the detail screen.
(:background)
module Fetcher {
    const URL = "https://pm25.gistda.or.th/rest/getPm25byLocation";
    const BANGKOK_OFFSET = 7 * 3600;

    // The main location: a chosen district's centre or the last GPS fix, saved
    // in storage; until one is chosen, the defaults in the app settings.
    function request(callback as Method) as Void {
        var lat = Application.Properties.getValue("lat");
        var lng = Application.Properties.getValue("lng");
        var main = Storage.getValue("main");
        if (main instanceof Dictionary && main["lat"] != null && main["lng"] != null) {
            lat = main["lat"];
            lng = main["lng"];
        }
        var params = {"lat" => lat, "lng" => lng};
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(URL, params, options, callback);
    }

    // Returns a small dictionary on success, or null if the reply is unusable.
    // Keys: v (live PM2.5), avg (24 h average), t (reading time, epoch seconds),
    // hm ("HH:MM", Thai local time), s (up to 24 values, oldest first).
    function parse(code as Number, body) as Dictionary? {
        if (code != 200 || !(body instanceof Dictionary)) {
            return null;
        }
        var d = body["data"];
        if (!(d instanceof Dictionary)) {
            return null;
        }
        var v = num(d["pm25"]);
        if (v == null) {
            return null;
        }

        var series = [];
        var stamp = null;
        var g = d["graphHistory24hrs"];
        if (g instanceof Array) {
            for (var i = 0; i < g.size(); i++) {
                var pair = g[i];
                if (pair instanceof Array && pair.size() >= 2) {
                    var pv = num(pair[0]);
                    if (pv != null) {
                        series.add(pv);
                        stamp = pair[1];
                    }
                }
            }
        }

        // Timestamps end in "Z" but are Thai local time, so the Z is ignored
        // and 7 hours are taken off to get a true epoch time.
        // Without a readable time the reply is treated as a failure, so the
        // previous reading is kept rather than an old one looking fresh.
        var t = parseThai(stamp);
        if (t == null) {
            return null;
        }
        var hm = (stamp as String).substring(11, 16);
        var result = {
            "v" => v,
            "avg" => num(d["pm25Avg24hrs"]),
            "t" => t,
            // When this fetch succeeded: pages use it to avoid fetching again
            // on every page change, as "t" can be over an hour old.
            "ft" => Time.now().value(),
            "hm" => hm,
            "s" => series
        };
        var loc = d["loc"];
        if (loc instanceof Dictionary) {
            result["place"] = loc["ap_en"];
            result["pv"] = loc["pv_en"];
            result["pvId"] = loc["pv_idn"];
        }
        addDistricts(d["pm25_amphoe"], result);
        return result;
    }

    // The reply lists every district in the main location's province with its
    // current reading. Adds:
    //   "f"   favourites found here, in the user's order: [id, name, value, 24 h avg]
    //   "rk"  the two highest and two lowest districts: [name, value], highest first
    //   "dhm" the districts' reading time ("HH:MM")
    //   "d"   the [id, name] list for the pickers, only when the province changed
    //         since it was last saved, to keep the background's data small
    function addDistricts(a, result as Dictionary) as Void {
        if (!(a instanceof Array)) {
            return;
        }
        var favs = Storage.getValue("favs");
        var f = [];
        var hi1 = null;
        var hi2 = null;
        var lo1 = null;
        var lo2 = null;
        var dhm = null;
        for (var i = 0; i < a.size(); i++) {
            var x = a[i];
            if (!(x instanceof Dictionary)) {
                continue;
            }
            var v = num(x["pm25"]);
            if (v == null) {
                continue;
            }
            var row = [x["ap_en"], v];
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
            if (dhm == null && x["dt"] instanceof String && (x["dt"] as String).length() >= 16) {
                dhm = (x["dt"] as String).substring(11, 16);
            }
        }
        if (favs instanceof Array) {
            for (var k = 0; k < favs.size(); k++) {
                for (var i = 0; i < a.size(); i++) {
                    var x = a[i];
                    if (x instanceof Dictionary && x["ap_idn"] == favs[k]) {
                        var fv = num(x["pm25"]);
                        if (fv != null) {
                            f.add([x["ap_idn"], x["ap_en"], fv, num(x["pm25Avg24hr"])]);
                        }
                        break;
                    }
                }
            }
        }
        result["f"] = f;
        if (hi2 != null && lo2 != null) {
            result["rk"] = [hi1, hi2, lo2, lo1];
        }
        result["dhm"] = dhm;
        if (Storage.getValue("districtsPv") != result["pvId"]) {
            var list = [];
            for (var i = 0; i < a.size(); i++) {
                var x = a[i];
                if (x instanceof Dictionary && x["ap_idn"] != null && x["ap_en"] instanceof String) {
                    list.add([x["ap_idn"], x["ap_en"]]);
                }
            }
            result["d"] = list;
        }
    }

    function num(x) as Float? {
        if (x instanceof Number || x instanceof Float || x instanceof Double || x instanceof Long) {
            return x.toFloat();
        }
        if (x instanceof String) {
            return x.toFloat();
        }
        return null;
    }

    // Expects "YYYY-MM-DDTHH:MM..." (or a space instead of the T).
    function parseThai(s) as Number? {
        if (!(s instanceof String) || s.length() < 16) {
            return null;
        }
        var y = s.substring(0, 4).toNumber();
        var mo = s.substring(5, 7).toNumber();
        var da = s.substring(8, 10).toNumber();
        var h = s.substring(11, 13).toNumber();
        var mi = s.substring(14, 16).toNumber();
        if (y == null || mo == null || da == null || h == null || mi == null) {
            return null;
        }
        var m = Time.Gregorian.moment({
            :year => y, :month => mo, :day => da, :hour => h, :minute => mi, :second => 0
        });
        return m.value() - BANGKOK_OFFSET;
    }
}

import Toybox.Lang;
import Toybox.Communications;
import Toybox.Application;
import Toybox.Time;

// One request to GISTDA, shared by the background service and the detail screen.
(:background)
module Fetcher {
    const URL = "https://pm25.gistda.or.th/rest/getPm25byLocation";
    const BANGKOK_OFFSET = 7 * 3600;

    function request(callback as Method) as Void {
        var params = {
            "lat" => Application.Properties.getValue("lat"),
            "lng" => Application.Properties.getValue("lng")
        };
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
        return {
            "v" => v,
            "avg" => num(d["pm25Avg24hrs"]),
            "t" => t,
            "hm" => hm,
            "s" => series
        };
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

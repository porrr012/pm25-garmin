import Toybox.Lang;
import Toybox.Communications;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Time;
import Toybox.Weather;
import Toybox.System;

// The main location's [lat, lng]: a chosen district's centre or the last GPS
// fix, saved in storage; until one is chosen, the defaults in the app settings.
// Used by the request and by the glance, so it is kept apart and small.
(:background :glance)
module Where {
    function coords() as Array {
        var main = Storage.getValue("main");
        if (main instanceof Dictionary) {
            if (main["lat"] != null && main["lng"] != null) {
                return [main["lat"], main["lng"]];
            }
            // A district picked offline: its centre is not known yet.
            if ("district".equals(main["mode"])) {
                return [null, null];
            }
        }
        return [Application.Properties.getValue("lat"), Application.Properties.getValue("lng")];
    }

    // GISTDA only covers Thailand. A location outside this box (weather or GPS,
    // for example when abroad) is not taken, so the last place in Thailand stays.
    function inThailand(lat as Numeric, lng as Numeric) as Boolean {
        return lat > 5.5 && lat < 20.5 && lng > 97.3 && lng < 105.7;
    }
}

// One request to GISTDA, shared by the background service and the detail screen.
(:background)
module Fetcher {
    const URL = "https://pm25.gistda.or.th/rest/getPm25byLocation";
    const BBOX_URL = "https://pm25.gistda.or.th/rest/getbbox";
    const OFFLINE = -104;   // Communications.BLE_CONNECTION_UNAVAILABLE
    const BANGKOK_OFFSET = 7 * 3600;

    const WEATHER_FRESH = 6 * 3600;   // a weather location older than this is ignored
    const NEW_CITY = 0.1;             // degrees, about 11 km: the user has moved city

    // Where the request in flight was made, so the reading can say which
    // place it belongs to; and the weather's observation time, when the place
    // came from the phone's weather rather than the saved main location.
    var _at as Array? = null;
    var _atw as Number? = null;
    // A district whose centre this fetch looked up first (else null), and
    // the caller's callback while that lookup runs.
    var _aid = null;
    var _cb as Method? = null;

    // True if the watch can reach the internet (through the phone or Wi-Fi).
    function online() as Boolean {
        var s = System.getDeviceSettings();
        return s has :connectionAvailable ? s.connectionAvailable : s.phoneConnected;
    }

    // With no connection nothing is sent: the callback gets OFFLINE at once,
    // so the pages do not wait on a request the watch would hold. A district
    // picked offline first gets its centre from GISTDA (a reply of about
    // 150 bytes), once; Reading.apply saves it.
    function request(callback as Method) as Void {
        _aid = null;
        if (!online()) {
            callback.invoke(OFFLINE, null);
            return;
        }
        _at = requestCoords();
        if (_at[0] == null || _at[1] == null) {
            var main = Storage.getValue("main") as Dictionary;
            _aid = main["id"];
            _cb = callback;
            Communications.makeWebRequest(BBOX_URL, {"id" => _aid}, options(),
                new Lang.Method(Fetcher, :onBbox) as Method);
            return;
        }
        send(callback);
    }

    function options() as Dictionary {
        return {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
    }

    function send(callback as Method) as Void {
        Communications.makeWebRequest(URL, {"lat" => _at[0], "lng" => _at[1]}, options(), callback);
    }

    function onBbox(code as Number, body) as Void {
        var cb = _cb as Method;
        _cb = null;
        var c = code == 200 ? centre(body) : null;
        if (c == null) {
            _aid = null;
            cb.invoke(code == 200 ? -1 : code, null);
            return;
        }
        _at = c;
        send(cb);
    }

    function centre(body) as Array? {
        if (!(body instanceof Dictionary) || !(body["data"] instanceof Array) || body["data"].size() == 0) {
            return null;
        }
        var b = body["data"][0];
        if (!(b instanceof Dictionary)) {
            return null;
        }
        var a1 = num(b["minlat"]);
        var a2 = num(b["maxlat"]);
        var b1 = num(b["minlng"]);
        var b2 = num(b["maxlng"]);
        if (a1 == null || a2 == null || b1 == null || b2 == null) {
            return null;
        }
        var x = (a1 + a2) / 2;
        var y = (b1 + b2) / 2;
        return x < y ? [x, y] : [y, x];
    }


    // The saved main location, except in "Current location" mode when the
    // phone's weather location is newer, under 6 hours old and in another city
    // (over about 11 km away). The weather location is only accurate to about
    // a city, so a precise GPS fix nearby is kept. Works in the background,
    // which cannot use GPS, so the place follows the user when travelling.
    function requestCoords() as Array {
        _atw = null;
        var c = Where.coords();
        var m = Storage.getValue("main");
        if (!(m instanceof Dictionary) || !(Toybox has :Weather)) {
            return c;
        }
        var main = m as Dictionary;
        if (!"gps".equals(main["mode"])) {
            return c;
        }
        var w = Weather.getCurrentConditions();
        if (w == null || w.observationLocationPosition == null || w.observationTime == null) {
            return c;
        }
        var t = w.observationTime.value();
        var mw = main["when"];
        if (Time.now().value() - t > WEATHER_FRESH || (mw != null && t <= mw)) {
            return c;
        }
        var d = w.observationLocationPosition.toDegrees();
        var lat = d[0].toFloat();
        var lng = d[1].toFloat();
        if (!Where.inThailand(lat, lng)) {
            return c;
        }
        if (c[0] != null && c[1] != null
                && (c[0] - lat).abs() < NEW_CITY && (c[1] - lng).abs() < NEW_CITY) {
            return c;
        }
        _atw = t;
        return [lat, lng];
    }

    // Returns a small dictionary on success, or null if the reply is unusable.
    // Keys: v (live PM2.5), avg (24 h average), t (reading time, epoch seconds),
    // hm ("HH:MM", Thai local time), s (up to 24 values, oldest first),
    // at ([lat, lng] the request was made for), atw (the weather's time when
    // that place came from the phone's weather, else null), aid (the district
    // whose centre was looked up for this fetch, else null).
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
            "hm" => hm,
            "s" => series,
            "at" => _at,
            "atw" => _atw,
            "aid" => _aid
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

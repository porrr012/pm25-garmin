import Toybox.Lang;
import Toybox.Communications;
import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Time;
import Toybox.Weather;
import Toybox.System;

// The main location: a chosen district (fetched by its GISTDA id) or a
// [lat, lng] (the last GPS fix, saved in storage; until one is chosen, the
// defaults in the app settings). Used by the request and by the glance, so it
// is kept apart and small.
(:background :glance)
module Where {
    // The chosen district's id, or null when the main location is a point.
    function districtId() {
        var main = Storage.getValue("main");
        if (main instanceof Dictionary && "district".equals(main["mode"])) {
            return main["id"];
        }
        return null;
    }

    // The point's [lat, lng]. A district saved by an earlier version may also
    // have its centre here; Reading.isForMain uses it for readings from then.
    function coords() as Array {
        var main = Storage.getValue("main");
        if (main instanceof Dictionary && main["lat"] != null && main["lng"] != null) {
            return [main["lat"], main["lng"]];
        }
        return [Application.Properties.getValue("lat"), Application.Properties.getValue("lng")];
    }

    // GISTDA only covers Thailand. A location outside this box (weather or GPS,
    // for example when abroad) is not taken, so the last place in Thailand stays.
    function inThailand(lat as Numeric, lng as Numeric) as Boolean {
        return lat > 5.5 && lat < 20.5 && lng > 97.3 && lng < 105.7;
    }
}

// The main location's reading from GISTDA's official API (Check Phoon,
// address in source/Api.mc, used with permission), shared by the background
// service and the pages. The province's district list is a separate request,
// made only by the pages (see Districts.mc).
(:background)
module Fetcher {
    const OFFLINE = -104;   // Communications.BLE_CONNECTION_UNAVAILABLE
    const BANGKOK_OFFSET = 7 * 3600;

    const WEATHER_FRESH = 6 * 3600;   // a weather location older than this is ignored
    const NEW_CITY = 0.1;             // degrees, about 11 km: the user has moved city

    // What the request in flight was made for, so the reading can say which
    // place it belongs to: a district id, or [lat, lng] for a point; and the
    // weather's observation time, when the point came from the phone's
    // weather rather than the saved main location.
    var _at = null;
    var _atw as Number? = null;

    // True if the watch can reach the internet (through the phone or Wi-Fi).
    function online() as Boolean {
        var s = System.getDeviceSettings();
        return s has :connectionAvailable ? s.connectionAvailable : s.phoneConnected;
    }

    // With no connection nothing is sent: the callback gets OFFLINE at once,
    // so the pages do not wait on a request the watch would hold.
    function request(callback as Method) as Void {
        if (!online()) {
            callback.invoke(OFFLINE, null);
            return;
        }
        var id = Where.districtId();
        var params;
        if (id != null) {
            _at = id;
            _atw = null;
            params = {"id" => id.toString(), "pollutant" => "pm25"};
        } else {
            _at = requestCoords();
            params = {"lat" => _at[0], "lon" => _at[1], "pollutant" => "pm25"};
        }
        Communications.makeWebRequest(Api.BASE + "/admin", params, options(), callback);
    }

    function options() as Dictionary {
        return {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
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
    // at (the district id or [lat, lng] the request was made for), atw (the
    // weather's time when that point came from the phone's weather, else
    // null), place (district name), pv and pvId (province name and id).
    function parse(code as Number, body) as Dictionary? {
        if (code != 200 || !(body instanceof Dictionary)) {
            return null;
        }
        var d = body["data"];
        if (!(d instanceof Dictionary)) {
            return null;
        }
        var v = num(d["value"]);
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

        // Without a readable time the reply is treated as a failure, so the
        // previous reading is kept rather than an old one looking fresh.
        var t = parseThai(stamp);
        if (t == null) {
            return null;
        }
        var stats = d["graphHistoryStats"];
        var result = {
            "v" => v,
            "avg" => stats instanceof Dictionary ? num(stats["mean"]) : null,
            "t" => t,
            "hm" => (stamp as String).substring(11, 16),
            "s" => series,
            "at" => _at,
            "atw" => _atw
        };
        var loc = d["location"];
        if (loc instanceof Dictionary) {
            result["place"] = loc["amphoeNameEn"];
            result["pv"] = loc["provinceNameEn"];
            result["pvId"] = toId(loc["provinceId"]);
        }
        return result;
    }

    // GISTDA ids come as text ("1007"); the app keeps them as numbers, as
    // the favourites saved by earlier versions are.
    function toId(x) as Number? {
        if (x instanceof Number) {
            return x;
        }
        return x instanceof String ? x.toNumber() : null;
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

    // Expects "YYYY-MM-DDTHH:MM..." in Thai local time (GISTDA adds
    // "+07:00"), and gives epoch seconds.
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

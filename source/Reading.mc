import Toybox.Lang;
import Toybox.Application.Storage;
import Toybox.Time;

// The cached reading. A failed fetch never overwrites it.
(:glance)
module Reading {
    const STALE_SECS = 7200;      // older than 2 h: dim the number and say "Old"
    const REFRESH_SECS = 3600;    // older than 1 h when opened: fetch now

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
    function apply(result as Dictionary?) as Void {
        if (result != null) {
            Storage.setValue("reading", result);
        }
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

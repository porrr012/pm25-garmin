import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;

// When to fetch. GISTDA publishes each hourly reading several minutes past
// the hour, so the background fetches once an hour at FETCH_MIN past, and
// again at RETRY_MIN past only if that fetch failed or GISTDA had not yet
// published the new hour. Change the minutes here.
// Thai time is a whole number of hours from UTC, so clock hours match.
(:background :glance)
module Schedule {
    const FETCH_MIN = 15;
    const RETRY_MIN = 45;

    // The hour GISTDA should have published by now (epoch seconds of its
    // reading time): this hour from FETCH_MIN past, before that the last one.
    function expectedHour() as Number {
        var now = Time.now().value();
        var hs = now - now % 3600;
        return now - hs >= FETCH_MIN * 60 ? hs : hs - 3600;
    }

    // Books the next background fetch, given the reading time of the latest
    // good reply (null if the fetch failed). Each booking is a single run at
    // a clock time, so every run books the next one.
    function book(t as Number?) as Void {
        var last = Background.getLastTemporalEventTime();
        var next = nextAt(Time.now().value(), t, last != null ? last.value() : null);
        try {
            Background.registerForTemporalEvent(new Time.Moment(next));
        } catch (e) {
            // Left unbooked; the next time the app or glance starts books again.
        }
    }

    // The next fetch time for a given now, reading time and last run (all in
    // epoch seconds; t and last may be null).
    function nextAt(now as Number, t as Number?, last as Number?) as Number {
        var hs = now - now % 3600;
        var m = now - hs;
        var next;
        if (t != null && t >= hs) {
            next = hs + 3600 + FETCH_MIN * 60;    // have this hour's reading
        } else if (m < FETCH_MIN * 60) {
            next = hs + FETCH_MIN * 60;
        } else if (m < RETRY_MIN * 60) {
            next = hs + RETRY_MIN * 60;           // retry this hour
        } else {
            next = hs + 3600 + FETCH_MIN * 60;
        }
        // The watch needs runs at least 5 minutes apart.
        if (last != null && next < last + 300) {
            next = last + 300;
        }
        return next;
    }
}

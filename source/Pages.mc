import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// The main location's reading. The Favourites and Ranking pages' district
// list is a second request (see Districts), made after this one when needed.
module Refresh {
    var busy as Boolean = false;
    // Set when the main location or the favourites change: fetch again as
    // soon as possible, even if a fetch is already running.
    var pending as Boolean = false;
    // When the last fetch was started (successful or not), so a failing
    // connection is not retried on every page change.
    var lastTry as Number = 0;
    // A request the watch holds (for example when the phone drops mid-way)
    // stops showing as "Loading..." after SLOW_SECS; its reply still counts.
    const SLOW_SECS = 20;
    var _slow as Timer.Timer? = null;
    // Set while the one automatic retry after a failure runs.
    var retried as Boolean = false;

    // START button: always fetch, and show that it is working.
    function now() as Void {
        if (busy && Time.now().value() - lastTry < SLOW_SECS) {
            return;
        }
        busy = true;
        pending = false;
        lastTry = Time.now().value();
        Fetcher.request(new Lang.Method(Refresh, :onReply));
        if (busy) {
            if (_slow == null) {
                _slow = new Timer.Timer();
            } else {
                _slow.stop();
            }
            _slow.start(new Lang.Method(Refresh, :onSlow), SLOW_SECS * 1000 + 500, false);
        }
        WatchUi.requestUpdate();
    }

    // True while the pages should say "Loading..." or "Refreshing...".
    function waiting() as Boolean {
        return (busy && Time.now().value() - lastTry < SLOW_SECS) || (pending && !busy);
    }

    function onSlow() as Void {
        WatchUi.requestUpdate();
    }

    // Opening a page when the reading is older than the hour GISTDA should
    // have published by now (see Schedule), or after a setting changed: fetch
    // now. If GISTDA is late, RETRY_SECS stops a fetch on every page change.
    // A reading for an earlier main location is due at once (the app may have
    // closed before the new place's fetch finished).
    function ifNeeded() as Void {
        var r = Reading.load();
        var due = r == null || r["t"] < Schedule.expectedHour() || !Reading.isForMain(r);
        if (pending || (due && Time.now().value() - lastTry > Reading.RETRY_SECS)) {
            now();
        }
    }

    function onReply(code as Number, body) as Void {
        busy = false;
        var result = Fetcher.parse(code, body);
        // A good reply also moves the next background fetch, so a reading
        // already got this hour is not fetched again at the retry minute.
        if (result != null) {
            Schedule.book(result["t"]);
        }
        Reading.apply(result);
        // A failure with a connection now there (such as a request the watch
        // held until the phone came back) is retried once, straight away.
        var retry = result == null && !retried && Fetcher.online();
        retried = retry;
        if (pending || retry) {
            now();
        } else {
            Districts.afterMain(result != null);
        }
        // Settings shows the district a Current location reading is in.
        Settings.updateLabels();
        WatchUi.requestUpdate();
    }
}

// Page 1 is the main location, page 2 the favourites (only when the user has
// chosen at least one), page 3 the province ranking.
module Pages {
    function list() as Array<Number> {
        return Reading.favIds().size() > 0 ? [1, 2, 3] : [1, 3];
    }

    function show(page as Number, slide as WatchUi.SlideType) as Void {
        var view;
        if (page == 2) {
            view = new FavouritesView();
        } else if (page == 3) {
            view = new RankingView();
        } else {
            view = new DetailView();
        }
        WatchUi.switchToView(view, new PageDelegate(page), slide);
    }

    // The page after (step 1) or before (step -1) this one, going round.
    function next(page as Number, step as Number) as Number {
        var l = list();
        var i = l.indexOf(page);
        if (i < 0) {
            return 1;
        }
        return l[(i + step + l.size()) % l.size()];
    }

    // Small vertical dots on the right edge, one for each page.
    function drawDots(dc as Dc, page as Number) as Void {
        var l = list();
        var x = dc.getWidth() - 14;
        var y = dc.getHeight() / 2 - (l.size() - 1) * 6;
        for (var i = 0; i < l.size(); i++) {
            if (l[i] == page) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x, y + i * 12, 4);
            } else {
                dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x, y + i * 12, 3);
            }
        }
    }

    // The 24 h average line: a grey label and a white number, so the number
    // stands out but stays quieter than the hourly reading. Left-aligned at x,
    // or centred on x. Returns its width. The main page uses the short label
    // (the line sits beside the number); the single favourite, which has the
    // width, spells it out.
    const AVG_SHORT = "24h avg ";
    const AVG_LONG = "24h average ";
    function drawAvg(dc as Dc, x as Numeric, y as Numeric, label as String, num as String, centred as Boolean) as Number {
        var f = Graphics.FONT_XTINY;
        var lw = dc.getTextWidthInPixels(label, f);
        var w = lw + dc.getTextWidthInPixels(num, f);
        var left = centred ? x - w / 2 : x;
        var j = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left, y, f, label, j);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + lw, y, f, num, j);
        return w;
    }

    // For the Favourites and Ranking pages: "Refreshing..." while a fetch
    // runs, otherwise the time of the district list's reading.
    function drawFooter(dc as Dc, hm) as Void {
        var text = "";
        if (Refresh.waiting() || Districts.waiting()) {
            text = "Refreshing...";
        } else if (hm != null) {
            text = "Last updated " + hm;
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.88, Graphics.FONT_XTINY, text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

// Shared by every page.
class PageDelegate extends WatchUi.BehaviorDelegate {
    private var _page as Number;

    function initialize(page as Number) {
        BehaviorDelegate.initialize();
        _page = page;
    }

    // Only the physical START button refreshes. A press of it arrives here as
    // KEY_ENTER; a screen tap never does (tested in the simulator on both watches).
    function onKeyPressed(keyEvent as KeyEvent) as Boolean {
        if (keyEvent.getKey() == WatchUi.KEY_ENTER) {
            // In "Current location" mode, first take the watch's latest
            // position (such as from a run since the app opened); GPS is not
            // turned on. Then the main reading, then the district list.
            MainLocation.updateFromGps();
            Districts.force = true;
            Refresh.now();
            return true;
        }
        return false;
    }

    // Both START and a screen tap also arrive here, so it must not refresh.
    function onSelect() as Boolean {
        return true;
    }

    // DOWN button or swipe up.
    function onNextPage() as Boolean {
        Pages.show(Pages.next(_page, 1), WatchUi.SLIDE_UP);
        return true;
    }

    // UP button or swipe down.
    function onPreviousPage() as Boolean {
        Pages.show(Pages.next(_page, -1), WatchUi.SLIDE_DOWN);
        return true;
    }

    // Hold UP (Forerunner) or the bottom button (vivoactive).
    function onMenu() as Boolean {
        Settings.open();
        return true;
    }
}

// A page of rows whose names may be too long for their space: those scroll
// right to left, pause, and start again.
class ScrollView extends WatchUi.View {
    private const TICK_MS = 100;
    private const PAUSE = 15;     // ticks to rest at each end
    private const SPEED = 3;      // pixels per tick

    private var _timer as Timer.Timer?;
    private var _tick as Number = 0;
    protected var _scrolling as Boolean = false;

    function initialize() {
        View.initialize();
    }

    function onHide() as Void {
        stopTimer();
    }

    function onTick() as Void {
        _tick++;
        WatchUi.requestUpdate();
    }

    // Call at the end of onUpdate: runs the timer only while something scrolls.
    protected function updateTimer() as Void {
        if (_scrolling) {
            if (_timer == null) {
                _timer = new Timer.Timer();
                _timer.start(method(:onTick), TICK_MS, true);
            }
        } else {
            stopTimer();
        }
    }

    private function stopTimer() as Void {
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    // Rows of name and number. rows: [name, value]; ys: their centres.
    protected function drawRows(dc as Dc, rows as Array, ys as Array, stale as Boolean) as Void {
        var w = dc.getWidth();
        for (var i = 0; i < rows.size(); i++) {
            var v = rows[i][1] as Float;
            var num = v.format("%.0f");
            var room = w * 0.85 - dc.getTextWidthInPixels(num, Graphics.FONT_SMALL) - 8 - w * 0.13;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            drawName(dc, rows[i][0] as String, Graphics.FONT_TINY, w * 0.13, ys[i], room, false);
            dc.setColor(stale ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[Bands.indexOf(v)], Graphics.COLOR_TRANSPARENT);
            dc.drawText(w * 0.85, ys[i], Graphics.FONT_SMALL, num,
                        Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Draws a name in the space from x to x + room. A name that fits is drawn
    // as is (centred if asked); a longer one scrolls inside that space.
    protected function drawName(dc as Dc, name as String, font as Graphics.FontType,
                                x as Numeric, y as Numeric, room as Numeric, centred as Boolean) as Void {
        var vc = Graphics.TEXT_JUSTIFY_VCENTER;
        var tw = dc.getTextWidthInPixels(name, font);
        if (tw <= room) {
            if (centred) {
                dc.drawText(x + room / 2, y, font, name, Graphics.TEXT_JUSTIFY_CENTER | vc);
            } else {
                dc.drawText(x, y, font, name, Graphics.TEXT_JUSTIFY_LEFT | vc);
            }
            return;
        }
        _scrolling = true;
        // Whole pixels: % needs whole numbers, and room can be fractional.
        var over = (tw - room).toNumber() + 1;
        var travel = (over + SPEED - 1) / SPEED;
        var t = _tick % (PAUSE + travel + PAUSE);
        var offset = 0;
        if (t >= PAUSE + travel) {
            offset = over;
        } else if (t > PAUSE) {
            offset = (t - PAUSE) * SPEED;
        }
        var fh = dc.getFontHeight(font);
        dc.setClip(x.toNumber(), (y - fh / 2).toNumber(), room.toNumber(), fh);
        dc.drawText(x - offset, y, font, name, Graphics.TEXT_JUSTIFY_LEFT | vc);
        dc.clearClip();
    }

    // A message in the middle, for "Loading..." and the like, with an
    // optional grey hint under it saying what to do or why.
    const TRY_AGAIN = "Press START to try again";
    protected function drawMessage(dc as Dc, text as String, hint as String?) as Void {
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var cx = dc.getWidth() / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, dc.getHeight() * 0.5, Graphics.FONT_SMALL, text, mid);
        if (hint != null) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, dc.getHeight() * 0.6, Graphics.FONT_XTINY, hint, mid);
        }
    }

    protected function drawTitle(dc as Dc, text as String) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.17, Graphics.FONT_XTINY, text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

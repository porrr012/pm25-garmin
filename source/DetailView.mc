import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Detail screen: place, big number, band, 24 h sparkline, freshness line.
class DetailView extends WatchUi.View {
    private var _busy as Boolean = false;

    function initialize() {
        View.initialize();
    }

    // Open after a long gap: fetch now rather than wait for the background.
    function onShow() as Void {
        refreshIfOld();
    }

    function refreshIfOld() as Void {
        var r = Reading.load();
        if (r == null || Reading.age(r) > Reading.REFRESH_SECS) {
            refreshNow();
        }
    }

    // START button: always fetch, and show that it is working.
    function refreshNow() as Void {
        if (_busy) {
            return;
        }
        _busy = true;
        Fetcher.request(method(:onReply));
        WatchUi.requestUpdate();
    }

    function onReply(code as Number, body) as Void {
        _busy = false;
        Reading.apply(Fetcher.parse(code, body));
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var r = Reading.load();

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var place = Application.Properties.getValue("place");
        dc.drawText(cx, h * 0.12, Graphics.FONT_XTINY, place != null ? place : "", mid);

        if (r == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.5, Graphics.FONT_SMALL, _busy ? "Loading..." : "No data yet", mid);
            return;
        }

        var band = Bands.indexOf(r["v"]);
        var colour = Reading.isStale(r) ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[band];

        // Number on the left, band and 24 h average stacked on its right,
        // so the lower half is free for a bigger chart.
        // The pair is centred as a whole, so long labels such as "Unhealthy" fit.
        var lv = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var number = r["v"].format("%.0f");
        var label = Bands.LABELS[band];
        var unit = "µg/m³";
        var avg = "24 h avg " + avgText(r);
        var lw = dc.getTextWidthInPixels(label, Graphics.FONT_SMALL);
        var aw = dc.getTextWidthInPixels(avg, Graphics.FONT_XTINY);
        var textW = lw > aw ? lw : aw;
        var gap = 10;
        // A smaller number font when the pair is too wide for this row of the round screen.
        var nf = Graphics.FONT_NUMBER_HOT;
        var nw = dc.getTextWidthInPixels(number, nf);
        if (nw + gap + textW > w * 0.74) {
            nf = Graphics.FONT_NUMBER_MEDIUM;
            nw = dc.getTextWidthInPixels(number, nf);
        }
        var left = cx - (nw + gap + textW) / 2;
        var tx = left + nw + gap;

        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left, h * 0.31, nf, number, lv);
        dc.drawText(tx, h * 0.245, Graphics.FONT_SMALL, label, lv);

        // The unit is only a reminder: smallest system font, dimmed.
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, h * 0.32, Graphics.FONT_XTINY, unit, lv);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, h * 0.385, Graphics.FONT_XTINY, avg, lv);

        drawSparkline(dc, r, w, h, colour);

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.87, Graphics.FONT_XTINY, _busy ? "Refreshing..." : Reading.status(r), mid);
    }

    private function avgText(r as Dictionary) as String {
        return r["avg"] != null ? r["avg"].format("%.0f") : "-";
    }

    private function drawSparkline(dc as Dc, r as Dictionary, w as Number, h as Number, colour as Number) as Void {
        var s = r["s"];
        if (s == null || s.size() < 2) {
            return;
        }
        var x0 = w * 0.12;
        var x1 = w * 0.88;
        var y0 = h * 0.48;   // top of the chart
        var y1 = h * 0.78;   // bottom of the chart
        var top = 40.0;      // always at least 40, so small wobbles stay small
        for (var i = 0; i < s.size(); i++) {
            if (s[i] > top) {
                top = s[i];
            }
        }
        var step = (x1 - x0) / (s.size() - 1);
        var scale = (y1 - y0) / top;
        var stale = Reading.isStale(r);

        // Each segment is split where it crosses a band limit, and each piece is
        // drawn in its band colour (dark grey for the whole line when stale).
        dc.setPenWidth(3);
        for (var i = 1; i < s.size(); i++) {
            var va = s[i - 1];
            var vb = s[i];
            var xa = x0 + step * (i - 1);
            var ts = [0.0];
            for (var k = 0; k < Bands.LIMITS.size(); k++) {
                // Walk the limits upwards for a rising segment, downwards for a falling one.
                var lim = Bands.LIMITS[vb >= va ? k : Bands.LIMITS.size() - 1 - k];
                if ((lim - va) * (lim - vb) < 0) {
                    ts.add((lim - va) / (vb - va));
                }
            }
            ts.add(1.0);
            for (var j = 1; j < ts.size(); j++) {
                var vm = va + (vb - va) * (ts[j - 1] + ts[j]) / 2;
                dc.setColor(stale ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[Bands.indexOf(vm)], Graphics.COLOR_TRANSPARENT);
                dc.drawLine(xa + step * ts[j - 1], y1 - scale * (va + (vb - va) * ts[j - 1]),
                            xa + step * ts[j], y1 - scale * (va + (vb - va) * ts[j]));
            }
        }
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x1, y1 - scale * s[s.size() - 1], 5);
        dc.setPenWidth(1);
    }
}

class DetailDelegate extends WatchUi.BehaviorDelegate {
    private var _view as DetailView;

    function initialize(view as DetailView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    // Only the physical START button refreshes. A press of it arrives here as
    // KEY_ENTER; a screen tap never does (tested in the simulator on both watches).
    function onKeyPressed(keyEvent as KeyEvent) as Boolean {
        if (keyEvent.getKey() == WatchUi.KEY_ENTER) {
            _view.refreshNow();
            return true;
        }
        return false;
    }

    // Both START and a screen tap also arrive here, so it must not refresh.
    function onSelect() as Boolean {
        return true;
    }
}

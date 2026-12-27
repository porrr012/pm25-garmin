import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Detail screen, page 1: place, big number, band, 24 h chart, freshness line.
// Refreshing is shared with the favourites page (see Refresh in Pages.mc).
class DetailView extends ScrollView {
    // Number fonts: medium, mild (see NumFonts.mc).
    private var _nums as Array;
    // How to open settings ("Hold UP: Settings"), shown on the bottom line
    // until settings are first opened; null after that.
    private var _hint as String?;

    function initialize() {
        ScrollView.initialize();
        _nums = NumFonts.load();
        _hint = Storage.getValue("seenSettings") == true ? null : WatchUi.loadResource(Rez.Strings.SettingsHint) as String;
    }

    // Open after a long gap: fetch now rather than wait for the background.
    function onShow() as Void {
        if (_hint != null && Storage.getValue("seenSettings") == true) {
            _hint = null;
        }
        Refresh.ifNeeded();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var r = Reading.load();
        // After the main location changed, the saved reading is the old
        // place's: it is not shown. The page waits for the new place, and if
        // that fetch fails it says so and offers START (the old reading is
        // kept in storage, just not shown under the new place).
        if (r != null && !Reading.isForMain(r)) {
            r = null;
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        // The place name sits inside the arc. It is centred if it fits between
        // the arc's inner edges at the height of its letters, and scrolls in
        // that space if not (as long names do on the other pages).
        _scrolling = false;
        var ny = h * 0.145;
        var cap = dc.getFontHeight(Graphics.FONT_XTINY) * 0.35;   // about half the letter height
        var inner = arcRadius(w, h) - 6;                           // just inside the thickest band
        var dy = h / 2 - (ny - cap);
        var room = 2 * Math.sqrt(inner * inner - dy * dy) - 4;     // less a small margin
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        drawName(dc, Reading.placeName(r), Graphics.FONT_XTINY, cx - room / 2, ny, room, true);

        if (r == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            var waiting = Refresh.waiting();
            dc.drawText(cx, h * 0.5, Graphics.FONT_SMALL, waiting ? "Loading..." : "No data yet", mid);
            if (!waiting) {
                dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, h * 0.6, Graphics.FONT_XTINY, "Press START to try again", mid);
            }
            updateTimer();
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
        // One number size for every band, so it never jumps: medium for one and
        // two digits, mild for three (100 and up, always "Unhealthy"), which also
        // takes the word down a size so the pair clears the arc's right end.
        var big = number.length() >= 3;
        var lf = big ? Graphics.FONT_TINY : Graphics.FONT_SMALL;
        var lw = dc.getTextWidthInPixels(label, lf);
        var aw = dc.getTextWidthInPixels(avg, Graphics.FONT_XTINY);
        var textW = lw > aw ? lw : aw;
        var gap = 10;
        var nf = big ? _nums[1] : _nums[0];
        var nw = Digits.width(dc, number, nf);
        var left = cx - (nw + gap + textW) / 2;
        var tx = left + nw + gap;

        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        Digits.draw(dc, left, h * 0.31, number, nf, false);
        // The word stays white: the number, arc and chart already carry the
        // colour, and white is the easiest to read (red and pale blue are not).
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, h * 0.245, lf, label, lv);

        // The unit is only a reminder: smallest system font, dimmed.
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, h * 0.32, Graphics.FONT_XTINY, unit, lv);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, h * 0.385, Graphics.FONT_XTINY, avg, lv);

        drawArc(dc, r["v"], w, h, colour);
        drawSparkline(dc, r, w, h, colour);

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.87, Graphics.FONT_XTINY, Refresh.waiting() ? "Refreshing..." : (_hint != null ? _hint : Reading.status(r)), mid);
        Pages.drawDots(dc, 1);
        updateTimer();
    }

    // The band colours at about a third of their brightness, for the bands the
    // reading is not in.
    const DIM = [0x1B4456, 0x004F00, 0x595900, 0x592C00, 0x540A0A];
    // The arc runs over the top of the screen, from 140 to 40 degrees (0 is three
    // o'clock, counting anticlockwise). Each band's length in degrees: the outer
    // two are trimmed to three quarters, since readings that low or high are
    // rare in Thailand, which keeps the arc's ends clear of the text.
    const ARC_START = 140.0;
    const ARC_SEGS = [15.3, 20.4, 20.4, 20.4, 15.3];
    const ARC_GAP = 2.0;

    // Kept in from the edge so the dot is not clipped.
    private function arcRadius(w as Number, h as Number) as Number {
        return (w < h ? w : h) / 2 - 12;
    }

    // A gauge along the top rim: the reading's band bright and thicker, the
    // others dim, and a white dot at the reading within its band.
    private function drawArc(dc as Dc, v as Numeric, w as Number, h as Number, colour as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var rad = arcRadius(w, h);
        var n = DIM.size();
        var band = Bands.indexOf(v);
        var a0 = ARC_START;
        var bandStart = ARC_START;
        for (var i = 0; i < n; i++) {
            if (i == band) {
                bandStart = a0;
            }
            dc.setPenWidth(i == band ? 10 : 6);
            dc.setColor(i == band ? colour : DIM[i], Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, rad, Graphics.ARC_CLOCKWISE, a0, a0 - ARC_SEGS[i]);
            a0 -= ARC_SEGS[i] + ARC_GAP;
        }
        dc.setPenWidth(1);

        var lo = band == 0 ? 0.0 : Bands.LIMITS[band - 1];
        var hi = band < n - 1 ? Bands.LIMITS[band] : Gauge.TOP;
        // Proportional within the band, held at the ends: 0 and below at the
        // start of blue, 150 and above at the end of red, never off the arc.
        var f = (v - lo) / (hi - lo);
        f = f < 0 ? 0.0 : (f > 1 ? 1.0 : f);
        var a = Math.toRadians(bandStart - f * ARC_SEGS[band]);
        var x = cx + rad * Math.cos(a);
        var y = cy - rad * Math.sin(a);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 10);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 8);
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
        var y0 = h * 0.46;   // top of the chart
        var y1 = h * 0.72;   // bottom of the chart, leaving room for the times below
        var top = 40.0;      // always at least 40, so small wobbles stay small
        for (var i = 0; i < s.size(); i++) {
            if (s[i] > top) {
                top = s[i];
            }
        }
        var step = (x1 - x0) / (s.size() - 1);
        var scale = (y1 - y0) / top;
        var stale = Reading.isStale(r);

        // Faint lines every 3 hours and the time every 6 hours, on Thai clock
        // hours. The points are hourly and the newest is at the reading time.
        var hm = r["hm"];
        if (hm instanceof String && hm.length() >= 2) {
            var last = hm.substring(0, 2).toNumber();
            if (last != null) {
                var ly = h * 0.765;
                // Half the visible width of the round screen at the labels' row,
                // so a label that would be cut off by the edge is left out.
                var dy = ly - h / 2;
                var half = Math.sqrt((w / 2) * (w / 2) - dy * dy);
                var lw = dc.getTextWidthInPixels("00", Graphics.FONT_XTINY);
                for (var i = 0; i < s.size(); i++) {
                    var hour = (last - (s.size() - 1 - i) + 48) % 24;
                    if (hour % 3 == 0) {
                        var x = x0 + step * i;
                        dc.setColor(0x242424, Graphics.COLOR_TRANSPARENT);
                        dc.drawLine(x, y0 - 4, x, y1);
                        if (hour % 6 == 0 && (x - w / 2).abs() + lw / 2 + 4 < half) {
                            dc.setColor(0x6E6E6E, Graphics.COLOR_TRANSPARENT);
                            dc.drawText(x, ly, Graphics.FONT_XTINY, hour.format("%02d"),
                                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                        }
                    }
                }
            }
        }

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

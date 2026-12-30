import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Page 2: the user's favourite districts. One favourite gets a full layout;
// two to five are rows of name and number.
class FavouritesView extends ScrollView {
    // Under "Not in this area": why the favourites are not shown.
    const AWAY = "Favourites are in another province";
    // The main page's number fonts: medium, mild (see NumFonts.mc); only
    // medium is used here.
    private var _nums as Array;

    function initialize() {
        ScrollView.initialize();
        _nums = NumFonts.load();
    }

    function onShow() as Void {
        if (Reading.favIds().size() == 0) {
            // All favourites were removed in the picker.
            Pages.show(1, WatchUi.SLIDE_DOWN);
            return;
        }
        Refresh.ifNeeded();
        Districts.ifNeeded();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        drawTitle(dc, "Favourites");
        var dv = Districts.current();
        var rows = (dv != null ? Districts.favRows(dv) : []) as Array;
        var stale = dv != null && Time.now().value() - dv["t"] > Reading.STALE_SECS;
        var waiting = Refresh.waiting() || Districts.waiting();
        var n = rows.size();
        _scrolling = false;

        if (n == 0) {
            // The province's list is in and none of them is on it: they are
            // in another province.
            if (dv != null) {
                drawMessage(dc, "Not in this area", AWAY);
            } else {
                drawMessage(dc, waiting ? "Loading..." : "No data yet", waiting ? null : TRY_AGAIN);
            }
        } else if (n == 1) {
            var v = rows[0][2] as Float;
            var band = Bands.indexOf(v);
            var colour = stale ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[band];
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            drawName(dc, rows[0][1] as String, Graphics.FONT_SMALL, w * 0.11, h * 0.28, w * 0.78, true);
            dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
            // The main page's number font, at medium for every reading: here
            // the number has its row to itself, so three digits fit at full
            // size (the main page drops them to mild to clear the arc).
            // Digits.mc keeps the spacing even.
            var number = v.format("%.0f");
            var nf = _nums[0];
            Digits.draw(dc, cx - Digits.width(dc, number, nf) / 2, h * 0.47, number, nf, false);
            dc.drawText(cx, h * 0.63, Graphics.FONT_SMALL, Bands.LABELS[band], mid);
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.71, Graphics.FONT_XTINY, "µg/m³", mid);
            var avg = rows[0][3];
            Pages.drawAvg(dc, cx, h * 0.78, Pages.AVG_LONG, avg != null ? avg.format("%.0f") : "-", true);
        } else {
            var gaps = [0, 0, 0.16, 0.14, 0.115, 0.095];
            var gap = h * gaps[n];
            var top = h * 0.53 - gap * (n - 1) / 2;
            var pairs = [];
            var ys = [];
            for (var i = 0; i < n; i++) {
                pairs.add([rows[i][1], rows[i][2]]);
                ys.add(top + gap * i);
            }
            drawRows(dc, pairs, ys, stale);
        }

        Pages.drawFooter(dc, dv != null ? dv["hm"] : null);
        Pages.drawDots(dc, 2);
        updateTimer();
    }
}

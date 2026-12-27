import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Page 2: the user's favourite districts. One favourite gets a full layout;
// two to five are rows of name and number.
class FavouritesView extends ScrollView {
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
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        drawTitle(dc, "Favourites");
        var rows = currentRows();
        var fv = Reading.favValues();
        var r = Reading.load();
        var stale = r != null && Reading.isStale(r);
        var n = rows.size();
        _scrolling = false;

        if (n == 0) {
            // A finished fetch that found none of them: they are in another province.
            var away = !Refresh.waiting() && fv != null && fv["f"] instanceof Array;
            drawMessage(dc, away ? "Not in this area" : (Refresh.waiting() ? "Loading..." : "No data yet"));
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
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            var avg = rows[0][3];
            dc.drawText(cx, h * 0.78, Graphics.FONT_XTINY, "24 h avg " + (avg != null ? avg.format("%.0f") : "-"), mid);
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

        Pages.drawFooter(dc, fv != null ? fv["hm"] : null);
        Pages.drawDots(dc, 2);
        updateTimer();
    }

    // The saved values for the current favourites, in the user's order. Right
    // after the favourites change, only those already fetched are shown.
    private function currentRows() as Array {
        var out = [];
        var fv = Reading.favValues();
        if (fv == null || !(fv["f"] instanceof Array)) {
            return out;
        }
        var saved = fv["f"] as Array;
        var ids = Reading.favIds();
        for (var k = 0; k < ids.size(); k++) {
            for (var i = 0; i < saved.size(); i++) {
                if (saved[i][0] == ids[k]) {
                    out.add(saved[i]);
                    break;
                }
            }
        }
        return out;
    }
}

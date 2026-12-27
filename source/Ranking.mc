import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Page 3: the two highest and the two lowest districts in the main
// location's province, highest first, with a line between the pairs.
class RankingView extends ScrollView {
    function initialize() {
        ScrollView.initialize();
    }

    function onShow() as Void {
        Refresh.ifNeeded();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var rk = Reading.rank();
        var rows = rk != null ? rk["r"] : null;

        drawTitle(dc, rk != null && rk["p"] != null ? rk["p"] : "Ranking");
        _scrolling = false;

        if (!(rows instanceof Array) || rows.size() < 4) {
            drawMessage(dc, Refresh.waiting() ? "Loading..." : "No data yet");
        } else {
            var r = Reading.load();
            drawRows(dc, rows, [h * 0.33, h * 0.44, h * 0.62, h * 0.73], r != null && Reading.isStale(r));
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(w * 0.15, h * 0.53, w * 0.85, h * 0.53);
            dc.setPenWidth(1);
        }

        Pages.drawFooter(dc, rk != null ? rk["hm"] : null);
        Pages.drawDots(dc, 3);
        updateTimer();
    }
}

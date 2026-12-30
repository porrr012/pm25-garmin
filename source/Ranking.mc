import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Page 3: the two highest and the two lowest districts in the main
// location's province, highest first, with a line between the pairs.
class RankingView extends ScrollView {
    function initialize() {
        ScrollView.initialize();
    }

    function onShow() as Void {
        Refresh.ifNeeded();
        Districts.ifNeeded(false);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var dv = Districts.current();
        var rows = dv != null ? Districts.rank(dv) : null;

        drawTitle(dc, dv != null && dv["p"] != null ? dv["p"] : "Ranking");
        _scrolling = false;

        if (!(rows instanceof Array) || rows.size() < 4) {
            var waiting = Refresh.waiting() || Districts.waiting();
            drawMessage(dc, waiting ? "Loading..." : "No data yet", waiting ? null : TRY_AGAIN);
        } else {
            var stale = Time.now().value() - dv["t"] > Reading.STALE_SECS;
            drawRows(dc, rows, [h * 0.33, h * 0.44, h * 0.62, h * 0.73], stale);
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(w * 0.15, h * 0.53, w * 0.85, h * 0.53);
            dc.setPenWidth(1);
        }

        Pages.drawFooter(dc, dv != null ? dv["hm"] : null);
        Pages.drawDots(dc, 3);
        updateTimer();
    }
}

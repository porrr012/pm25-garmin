import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Three rows: "PM2.5  10:00", the band gauge, then the band word on the left
// and the number on the right, both ends lined up with the gauge.
// Text is white so it stays readable over bright watch faces; only the number
// is in the band colour.
(:glance)
class PM25GlanceView extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();
        var r = Reading.load();
        var vc = Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.21, Graphics.FONT_GLANCE, "PM2.5", Graphics.TEXT_JUSTIFY_LEFT | vc);

        if (r == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(0, h * 0.7, Graphics.FONT_GLANCE, "No data yet", Graphics.TEXT_JUSTIFY_LEFT | vc);
            return;
        }

        // Straight after "PM2.5", not right-aligned: on round screens the right
        // edge of the glance area is off the visible part of the display.
        var tx = dc.getTextWidthInPixels("PM2.5", Graphics.FONT_GLANCE) + 10;
        dc.drawText(tx, h * 0.21, Graphics.FONT_GLANCE, Reading.shortStatus(r), Graphics.TEXT_JUSTIFY_LEFT | vc);

        var band = Bands.indexOf(r["v"]);
        var colour = Reading.isStale(r) ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[band];
        var number = r["v"].format("%.0f");
        var label = Bands.LABELS[band];

        // The gauge and the row under it run to the right edge of the glance
        // area, less a small margin, so the number sits far right in the middle
        // row of the glance list. (In the top row the round screen may cut the
        // end off, which is accepted.)
        var rowW = dc.getWidth() - 12;

        Gauge.draw(dc, 0, h * 0.45, rowW, 5, r["v"]);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.76, Graphics.FONT_GLANCE, label, Graphics.TEXT_JUSTIFY_LEFT | vc);
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rowW, h * 0.76, Graphics.FONT_GLANCE_NUMBER, number, Graphics.TEXT_JUSTIFY_RIGHT | vc);
    }
}

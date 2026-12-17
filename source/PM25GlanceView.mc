import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Two lines: "PM2.5  10:00" and "42  Caution". Text is white so it stays readable
// over bright watch faces; only the number is in the band colour.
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
        dc.drawText(0, h * 0.2, Graphics.FONT_GLANCE, "PM2.5", Graphics.TEXT_JUSTIFY_LEFT | vc);

        if (r == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(0, h * 0.72, Graphics.FONT_GLANCE, "No data yet", Graphics.TEXT_JUSTIFY_LEFT | vc);
            return;
        }

        // Straight after "PM2.5", not right-aligned: on round screens the right
        // edge of the glance area is off the visible part of the display.
        var tx = dc.getTextWidthInPixels("PM2.5", Graphics.FONT_GLANCE) + 10;
        dc.drawText(tx, h * 0.2, Graphics.FONT_GLANCE, Reading.shortStatus(r), Graphics.TEXT_JUSTIFY_LEFT | vc);

        var band = Bands.indexOf(r["v"]);
        var colour = Reading.isStale(r) ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[band];
        var number = r["v"].format("%.0f");

        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.56, Graphics.FONT_GLANCE_NUMBER, number, Graphics.TEXT_JUSTIFY_LEFT | vc);
        var nw = dc.getTextWidthInPixels(number, Graphics.FONT_GLANCE_NUMBER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(nw + 10, h * 0.56, Graphics.FONT_GLANCE, Bands.LABELS[band], Graphics.TEXT_JUSTIFY_LEFT | vc);

        // Kept short of the right edge, which round screens cut off.
        Gauge.draw(dc, 0, h * 0.86, dc.getWidth() * 0.62, 5, r["v"]);
    }
}

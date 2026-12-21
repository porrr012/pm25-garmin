import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Three rows: "PM2.5" left and the time right, the band gauge, then the band
// word left and the number right; the right-hand items line up with the gauge.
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

        // The main location changed and the new place has no reading yet:
        // an empty gauge and "--", not the old place's number.
        if (r["moved"] == true) {
            var end = Gauge.draw(dc, 0, (h * 0.475).toNumber(), dc.getWidth() - 12, 5, null);
            dc.drawText(0, h * 0.76, Graphics.FONT_GLANCE, "No data", Graphics.TEXT_JUSTIFY_LEFT | vc);
            dc.drawText(end, h * 0.76, Graphics.FONT_GLANCE_NUMBER, "--", Graphics.TEXT_JUSTIFY_RIGHT | vc);
            return;
        }

        var band = Bands.indexOf(r["v"]);
        var colour = Reading.isStale(r) ? Graphics.COLOR_DK_GRAY : Bands.COLOURS[band];
        var number = r["v"].format("%.0f");
        var label = Bands.LABELS[band];

        // The gauge runs to the right edge of the glance area, less a small
        // margin, and the time and the number are right-aligned with its end,
        // so they sit far right in the middle row of the glance list. (In the
        // top row the round screen may cut the right end off, which is accepted.)
        var right = Gauge.draw(dc, 0, (h * 0.475).toNumber(), dc.getWidth() - 12, 5, r["v"]);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(right, h * 0.21, Graphics.FONT_GLANCE, Reading.shortStatus(r), Graphics.TEXT_JUSTIFY_RIGHT | vc);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.76, Graphics.FONT_GLANCE, label, Graphics.TEXT_JUSTIFY_LEFT | vc);
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        Digits.draw(dc, right, h * 0.76, number, Graphics.FONT_GLANCE_NUMBER, true);
    }
}

import Toybox.Graphics;
import Toybox.Lang;

// A straight bar of the five band colours, with a white tick at the reading.
// The bands get equal widths (a true scale would make "Very good" a sliver and
// "Unhealthy" endless); the tick sits proportionally inside its own band.
// Drawn on the glance (the main page has its own arc and only uses TOP).
// Not needed in the background.
(:glance)
module Gauge {
    const TOP = 150.0;   // readings above this sit at the right end

    // Draws the gauge and returns where it really ends (x + drawn width), so
    // text can be lined up with it. Every band is a whole number of pixels wide
    // and every gap exactly GAP, so the spacing is even.
    const GAP = 4;

    // With no reading (v null) the bands are drawn without a tick.
    function draw(dc as Dc, x as Number, y as Number, width as Number, height as Number, v as Numeric?) as Number {
        var n = Bands.COLOURS.size();
        var seg = (width - GAP * (n - 1)) / n;   // whole pixels
        for (var i = 0; i < n; i++) {
            dc.setColor(Bands.COLOURS[i], Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + i * (seg + GAP), y, seg, height);
        }
        var end = x + n * seg + GAP * (n - 1);
        if (v == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            return end;
        }

        var band = Bands.indexOf(v);
        var lo = band == 0 ? 0.0 : Bands.LIMITS[band - 1];
        var hi = band < n - 1 ? Bands.LIMITS[band] : TOP;
        var f = (v - lo) / (hi - lo);
        f = f < 0 ? 0.0 : (f > 1 ? 1.0 : f);
        var tx = (x + band * (seg + GAP) + f * seg).toNumber();

        // Black edge first, so the white tick shows on the yellow band too.
        var over = height / 2 + 3;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(tx - 3, y - over, 7, height + over * 2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(tx - 1, y - over + 1, 3, height + over * 2 - 2);
        return end;
    }
}

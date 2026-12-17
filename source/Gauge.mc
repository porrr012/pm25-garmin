import Toybox.Graphics;
import Toybox.Lang;

// A straight bar of the five band colours, with a white tick at the reading.
// The bands get equal widths (a true scale would make "Very good" a sliver and
// "Unhealthy" endless); the tick sits proportionally inside its own band.
// Used by the glance and the main page; not needed in the background.
(:glance)
module Gauge {
    const TOP = 150.0;   // readings above this sit at the right end

    function draw(dc as Dc, x as Numeric, y as Numeric, width as Numeric, height as Numeric, v as Numeric) as Void {
        var n = Bands.COLOURS.size();
        var gap = 4;   // a clear space between the bands
        var seg = (width - gap * (n - 1)) / n.toFloat();
        for (var i = 0; i < n; i++) {
            dc.setColor(Bands.COLOURS[i], Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + i * (seg + gap), y, seg + 0.5, height);
        }

        var band = Bands.indexOf(v);
        var lo = band == 0 ? 0.0 : Bands.LIMITS[band - 1];
        var hi = band < n - 1 ? Bands.LIMITS[band] : TOP;
        var f = (v - lo) / (hi - lo);
        f = f < 0 ? 0.0 : (f > 1 ? 1.0 : f);
        var tx = (x + band * (seg + gap) + f * seg).toNumber();

        // Black edge first, so the white tick shows on the yellow band too.
        var over = height / 2 + 3;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(tx - 3, y - over, 7, height + over * 2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(tx - 1, y - over + 1, 3, height + over * 2 - 2);
    }
}

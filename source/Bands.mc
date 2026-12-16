import Toybox.Lang;

// The five official Thai 2023 PM2.5 bands (ug/m3), with short labels. The app
// applies them to the live hourly reading.
// Cut-offs use <=, so exactly 15, 25, 37.5 and 75 fall in the lower band.
// Thailand names the colours (blue, green, yellow, orange, red) but publishes no
// hex values. Blue is our own; green, yellow and orange are the US EPA AQI values
// (AirNow); red is the EPA's FF0000 softened slightly so it does not glare.
(:glance, :background)
module Bands {
    const COLOURS = [0x4FC3F7, 0x00E400, 0xFFFF00, 0xFF7E00, 0xF01E1E];
    const LABELS = ["Very good", "Good", "Moderate", "Caution", "Unhealthy"];
    const LIMITS = [15.0, 25.0, 37.5, 75.0];

    function indexOf(v as Numeric) as Number {
        for (var i = 0; i < LIMITS.size(); i++) {
            if (v <= LIMITS[i]) {
                return i;
            }
        }
        return LIMITS.size();
    }
}

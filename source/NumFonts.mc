import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// The main page's number fonts: medium (one and two digits), mild (three).
// The Forerunner 170 uses its own Roboto number fonts. The vivoactive 5 has no
// Roboto, so it loads bundled Roboto digits at the same sizes (see
// resources-vivoactive5/fonts), and both watches look the same.
// monkey.jungle keeps one version per watch.
(:systemNumbers)
module NumFonts {
    function load() as Array {
        return [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD];
    }
}

(:bundledNumbers)
module NumFonts {
    function load() as Array {
        return [WatchUi.loadResource(Rez.Fonts.NumMedium), WatchUi.loadResource(Rez.Fonts.NumMild)];
    }
}

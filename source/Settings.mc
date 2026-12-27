import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The main location, kept in storage as
// {"mode" => "gps" or "district", "id", "name", "lat", "lng"}.
// Fetcher reads lat and lng; until a choice is made it uses the app settings.
// A district picked offline has no lat and lng until Fetcher looks up its
// centre (see Fetcher.request).
module MainLocation {

    function get() as Dictionary? {
        var m = Storage.getValue("main");
        return m instanceof Dictionary ? m : null;
    }

    // For the settings menu.
    function label() as String {
        var m = get();
        if (m != null && "gps".equals(m["mode"])) {
            return "Current location";
        }
        if (m != null && m["name"] != null) {
            return m["name"];
        }
        return Reading.placeName(Reading.load());
    }

    function isGps() as Boolean {
        var m = get();
        return m != null && "gps".equals(m["mode"]);
    }

    function chosenId() {
        var m = get();
        return m != null && "district".equals(m["mode"]) ? m["id"] : null;
    }

    // Before the main location changes: remember a district's centre, so
    // picking it again needs no lookup (and works offline).
    function keepCentre() as Void {
        var m = get();
        if (m != null && "district".equals(m["mode"]) && m["lat"] != null && m["lng"] != null) {
            Reading.rememberCentre(m["id"], [m["lat"], m["lng"]]);
        }
    }

    // Current location: the watch's last fix now, then a fresh fix when it comes.
    function useGps() as Void {
        keepCentre();
        var m = get();
        var old = m != null ? m : {};
        Storage.setValue("main", {"mode" => "gps", "lat" => old["lat"], "lng" => old["lng"], "when" => old["when"]});
        Reading.markMoved();
        updateFromGps();
        Refresh.pending = true;
        if (Position has :enableLocationEvents) {
            Position.enableLocationEvents(Position.LOCATION_ONE_SHOT, new Lang.Method(MainLocation, :onPosition));
        }
    }

    // When the app opens in GPS mode: use the last fix the watch has.
    function updateFromGps() as Void {
        if (!isGps()) {
            return;
        }
        save(Position.getInfo());
    }

    function onPosition(info as Position.Info) as Void {
        if (isGps() && save(info)) {
            Refresh.pending = true;
            Refresh.now();
        }
    }

    // Saves a usable fix; true if it moved the location (by about 1 km or more).
    // A fix older than the saved place (which may have come from the phone's
    // weather, see Fetcher.requestCoords) is not used.
    function save(info as Position.Info?) as Boolean {
        if (info == null || info.position == null || info.accuracy == Position.QUALITY_NOT_AVAILABLE) {
            return false;
        }
        var when = info.when != null ? info.when.value() : Time.now().value();
        var m0 = get();
        if (m0 != null && "gps".equals(m0["mode"]) && m0["when"] != null && when <= m0["when"]) {
            return false;
        }
        var d = info.position.toDegrees();
        var lat = d[0].toFloat();
        var lng = d[1].toFloat();
        if (!Where.inThailand(lat, lng)) {
            return false;
        }
        var m = get();
        var moved = m == null || m["lat"] == null
            || (m["lat"] - lat).abs() > 0.01 || (m["lng"] - lng).abs() > 0.01;
        if (moved) {
            Storage.setValue("main", {"mode" => "gps", "lat" => lat, "lng" => lng, "when" => when});
            Reading.markMoved();
            if (m != null && m["lat"] != null) {
                Refresh.pending = true;
            }
        } else {
            // Same place, newer fix: remember its time, so an older weather
            // location does not replace it.
            m["when"] = when;
            Storage.setValue("main", m);
        }
        return moved;
    }

    // A district: saved at once, with its centre if it is already known.
    // Otherwise the next fetch looks the centre up first (Fetcher.request),
    // so picking works offline and fills in when the phone is back.
    function useDistrict(id, name as String) as Void {
        keepCentre();
        var m = {"mode" => "district", "id" => id, "name" => name};
        var c = Reading.knownCentre(id);
        if (c != null) {
            m["lat"] = c[0];
            m["lng"] = c[1];
        }
        Storage.setValue("main", m);
        Reading.markMoved();
        Refresh.pending = true;
        Refresh.now();
    }

}

module Settings {
    const MAX_FAVS = 5;
    var menu as WatchUi.Menu2? = null;

    // Hold UP: Main location and Favourites.
    function open() as Void {
        // The main page stops showing how to get here (see DetailView).
        Storage.setValue("seenSettings", true);
        menu = new WatchUi.Menu2({:title => "Settings"});
        menu.addItem(new WatchUi.MenuItem("Main location", "", :main, null));
        menu.addItem(new WatchUi.MenuItem("Favourites", "", :favs, null));
        updateLabels();
        WatchUi.pushView(menu, new SettingsDelegate(), WatchUi.SLIDE_UP);
    }

    function updateLabels() as Void {
        if (menu != null) {
            menu.getItem(0).setSubLabel(MainLocation.label());
            menu.getItem(1).setSubLabel(Reading.favIds().size() + " of " + MAX_FAVS);
            WatchUi.requestUpdate();
        }
    }

    // The district list arrives with the first fetch. Until then: fetch and say so.
    function districts() as Array? {
        var list = Storage.getValue("districts");
        if (list instanceof Array && list.size() > 0) {
            return sortByName(list);
        }
        Refresh.now();
        if (WatchUi has :showToast) {
            WatchUi.showToast("Loading districts", null);
        }
        return null;
    }

    // Current location, a line, then the districts.
    function openMainPicker() as Void {
        var list = districts();
        if (list == null) {
            return;
        }
        var h = System.getDeviceSettings().screenHeight;
        var picker = new WatchUi.CustomMenu((h * 0.2).toNumber(), Graphics.COLOR_BLACK,
                                            {:title => new MenuTitle("Main location")});
        var chosen = MainLocation.chosenId();
        picker.addItem(new LocationItem(:gps, "Current location", MainLocation.isGps(), true));
        for (var i = 0; i < list.size(); i++) {
            picker.addItem(new LocationItem(list[i][0], list[i][1], list[i][0] == chosen, false));
        }
        WatchUi.pushView(picker, new MainPickerDelegate(), WatchUi.SLIDE_UP);
    }

    // Tick up to five districts.
    function openFavPicker() as Void {
        var list = districts();
        if (list == null) {
            return;
        }
        var favs = Reading.favIds();
        var picker = new WatchUi.CheckboxMenu({:title => "Favourites (up to 5)"});
        for (var i = 0; i < list.size(); i++) {
            var id = list[i][0];
            picker.addItem(new WatchUi.CheckboxMenuItem(list[i][1], null, id, favs.indexOf(id) >= 0, null));
        }
        WatchUi.pushView(picker, new FavPickerDelegate(), WatchUi.SLIDE_UP);
    }

    // Insertion sort of [id, name] pairs by name.
    function sortByName(list as Array) as Array {
        var out = [];
        for (var i = 0; i < list.size(); i++) {
            var j = 0;
            while (j < out.size() && before(out[j][1], list[i][1])) {
                j++;
            }
            out = out.slice(0, j).addAll([list[i]]).addAll(out.slice(j, null));
        }
        return out;
    }

    function before(a as String, b as String) as Boolean {
        var x = a.toCharArray();
        var y = b.toCharArray();
        var n = x.size() < y.size() ? x.size() : y.size();
        for (var i = 0; i < n; i++) {
            if (x[i] != y[i]) {
                return x[i].toNumber() < y[i].toNumber();
            }
        }
        return x.size() < y.size();
    }
}

class SettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :main) {
            Settings.openMainPicker();
        } else {
            Settings.openFavPicker();
        }
    }

    function onBack() as Void {
        Settings.menu = null;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class MainPickerDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var it = item as LocationItem;
        if (item.getId() == :gps) {
            MainLocation.useGps();
        } else {
            MainLocation.useDistrict(item.getId(), it.name);
        }
        Settings.updateLabels();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// One row of the main location picker. The chosen row has a blue dot; the
// Current location row has a grey line under it, like the ranking page.
class LocationItem extends WatchUi.CustomMenuItem {
    var name as String;
    private var _chosen as Boolean;
    private var _line as Boolean;

    function initialize(id, name as String, chosen as Boolean, line as Boolean) {
        CustomMenuItem.initialize(id, {});
        self.name = name;
        _chosen = chosen;
        _line = line;
    }

    // The row can be narrower than the screen: on the Forerunner the menu keeps
    // a strip on the left for its focus bar. Centre on the screen, not the row.
    function draw(dc as Dc) as Void {
        var sw = System.getDeviceSettings().screenWidth;
        var h = dc.getHeight();
        var cx = dc.getWidth() - sw / 2;
        var focused = isFocused();
        // Step down one size at a time, so a focused row that is too wide for
        // the larger font is never smaller than it is when not focused.
        var font = focused ? Graphics.FONT_SMALL : Graphics.FONT_TINY;
        if (focused && dc.getTextWidthInPixels(name, font) > sw * 0.7) {
            font = Graphics.FONT_TINY;
        }
        if (dc.getTextWidthInPixels(name, font) > sw * 0.7) {
            font = Graphics.FONT_XTINY;
        }
        dc.setColor(focused ? Graphics.COLOR_WHITE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h / 2, font, name, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (_chosen) {
            var tw = dc.getTextWidthInPixels(name, font);
            dc.setColor(Bands.COLOURS[0], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx - tw / 2 - 12, h / 2, 4);
        }
        if (_line) {
            dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(cx - sw * 0.35, h - 2, cx + sw * 0.35, h - 2);
            dc.setPenWidth(1);
        }
    }
}

class MenuTitle extends WatchUi.Drawable {
    private var _text as String;

    function initialize(text as String) {
        Drawable.initialize({});
        _text = text;
    }

    function draw(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.6, Graphics.FONT_XTINY, _text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class FavPickerDelegate extends WatchUi.Menu2InputDelegate {
    private var _ids as Array;

    function initialize() {
        Menu2InputDelegate.initialize();
        _ids = Reading.favIds().slice(0, null);
    }

    // The item is already ticked or unticked when this is called.
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var box = item as WatchUi.CheckboxMenuItem;
        if (box.isChecked()) {
            if (_ids.size() >= Settings.MAX_FAVS) {
                box.setChecked(false);
                if (WatchUi has :showToast) {
                    WatchUi.showToast("Up to 5", null);
                }
            } else {
                _ids.add(id);
            }
        } else {
            _ids.remove(id);
        }
    }

    function onBack() as Void {
        save();
    }

    function onDone() as Void {
        save();
    }

    private function save() as Void {
        Storage.setValue("favs", _ids);
        Refresh.pending = true;
        Settings.updateLabels();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

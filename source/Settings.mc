import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The main location, kept in storage as {"mode" => "gps", "lat", "lng", "when"}
// or {"mode" => "district", "id", "name"}. Fetcher asks GISTDA for a point by
// its lat and lng and for a district by its id; until a choice is made it
// uses the app settings.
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

    // Current location: the watch's last fix now, then a fresh fix when it comes.
    function useGps() as Void {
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

    // A district: saved at once and fetched by its id, so picking works
    // offline and its reading comes when the phone is back.
    function useDistrict(id, name as String) as Void {
        Storage.setValue("main", {"mode" => "district", "id" => id, "name" => name});
        Reading.markMoved();
        Refresh.pending = true;
        Refresh.now();
    }

}

module Settings {
    const MAX_FAVS = 5;
    var menu as WatchUi.Menu2? = null;
    // The favourites' province list while it is open, and what is being
    // loaded for it: :pvs (the province names) or a province id.
    var provMenu as WatchUi.Menu2? = null;
    var waitFor = null;
    var waitName as String = "";
    // The province and district pickers serve Favourites (:favs) or the
    // main location's "Other province" (:main).
    var pickFor = :favs;
    // The main location picker while it is open, to add its districts to
    // when they arrive.
    var mainMenu as WatchUi.CustomMenu? = null;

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

    // The main location's province: from the chosen district's id, else from
    // the reading; null until known.
    function mainPv() {
        var id = MainLocation.chosenId();
        if (id != null) {
            return id / 100;
        }
        var r = Reading.load();
        return r != null && Reading.isForMain(r) ? r["pvId"] : null;
    }

    // The main province's district names, sorted: the saved list if it is
    // that province, else the saved names, else fetched (added to the open
    // picker when they come) and null for now.
    function mainList() as Array? {
        var pv = mainPv();
        var dv = Districts.load();
        if (dv != null && (pv == null || dv["pv"] == pv)) {
            return sortByName(Districts.mainNames());
        }
        if (pv != null) {
            var saved = Districts.names(pv);
            if (saved != null) {
                return saved;
            }
            waitFor = :mainList;
            Districts.fetchPick(pv);
        } else {
            // The province is not known yet: it comes with the main reading.
            Districts.want = true;
            Refresh.now();
        }
        toast("Loading districts");
        return null;
    }

    // Current location, Other province, a line, then the main province's
    // districts (added later if they are still loading).
    function openMainPicker() as Void {
        var h = System.getDeviceSettings().screenHeight;
        mainMenu = new WatchUi.CustomMenu((h * 0.2).toNumber(), Graphics.COLOR_BLACK,
                                          {:title => new MenuTitle("Main location")});
        mainMenu.addItem(new LocationItem(:gps, "Current location", MainLocation.isGps(), false));
        mainMenu.addItem(new LocationItem(:other, "Other province", false, true));
        var list = mainList();
        if (list != null) {
            addDistricts(list);
        }
        WatchUi.pushView(mainMenu, new MainPickerDelegate(), WatchUi.SLIDE_UP);
    }

    function addDistricts(list as Array) as Void {
        var m = mainMenu;
        if (m == null) {
            return;
        }
        var chosen = MainLocation.chosenId();
        for (var i = 0; i < list.size(); i++) {
            m.addItem(new LocationItem(list[i][0], list[i][1], list[i][0] == chosen, false));
        }
        WatchUi.requestUpdate();
    }

    // Favourites, step 1: the provinces, the main location's first.
    function openFavPicker() as Void {
        pickFor = :favs;
        openProvinces();
    }

    // The provinces, for Favourites or the main location (pickFor).
    function openProvinces() as Void {
        var pvs = Storage.getValue("pvs");
        if (!(pvs instanceof Array)) {
            waitFor = :pvs;
            toast("Loading provinces");
            Districts.fetchProvinces();
            return;
        }
        pvs = pvs as Array<Array>;
        var r = Reading.load();
        var here = r != null && Reading.isForMain(r) ? r["pvId"] : null;
        provMenu = new WatchUi.Menu2({:title => pickFor == :main ? "Main location" : "Favourites"});
        for (var i = 0; i < pvs.size(); i++) {
            if (pvs[i][0] == here) {
                provMenu.addItem(new WatchUi.MenuItem(pvs[i][1], provLabel(here, true), here, null));
            }
        }
        for (var i = 0; i < pvs.size(); i++) {
            if (pvs[i][0] != here) {
                provMenu.addItem(new WatchUi.MenuItem(pvs[i][1], provLabel(pvs[i][0], false), pvs[i][0], null));
            }
        }
        WatchUi.pushView(provMenu, new ProvincePickerDelegate(here), WatchUi.SLIDE_UP);
    }

    function provLabel(pv as Number, here as Boolean) as String? {
        if (pickFor == :main) {
            return here ? "You are here" : null;
        }
        var ids = Reading.favIds();
        var n = 0;
        for (var i = 0; i < ids.size(); i++) {
            if (ids[i] / 100 == pv) {
                n++;
            }
        }
        var chosen = n + " chosen";
        if (here) {
            return n > 0 ? "You are here, " + chosen : "You are here";
        }
        return n > 0 ? chosen : null;
    }

    // Favourites, step 2: tick districts in one province (five in all).
    // The main province's list is saved, and so are the names of the last
    // five provinces opened; any other is fetched first.
    function openDistricts(pv as Number, name as String) as Void {
        var dv = Districts.load();
        if (dv != null && dv["pv"] == pv) {
            showDistricts(dv, name);
            return;
        }
        if (Districts.pick != null && Districts.pick["pv"] == pv
                && Time.now().value() - Districts.pick["t"] < 3600) {
            showDistricts(Districts.pick, name);
            return;
        }
        var saved = Districts.names(pv);
        if (saved != null) {
            Districts.used(pv);
            showDistricts({"pv" => pv, "a" => saved}, name);
            return;
        }
        waitFor = pv;
        waitName = name;
        toast("Loading districts");
        Districts.fetchPick(pv);
    }

    function showDistricts(dv as Dictionary, name as String) as Void {
        var a = dv["a"] as Array;
        var list = [];
        for (var i = 0; i < a.size(); i++) {
            list.add([a[i][0], a[i][1]]);
        }
        list = sortByName(list);
        if (pickFor == :main) {
            // One district, with a blue dot on the current main location.
            var h = System.getDeviceSettings().screenHeight;
            var m = new WatchUi.CustomMenu((h * 0.2).toNumber(), Graphics.COLOR_BLACK,
                                           {:title => new MenuTitle(name)});
            var chosen = MainLocation.chosenId();
            for (var i = 0; i < list.size(); i++) {
                m.addItem(new LocationItem(list[i][0], list[i][1], list[i][0] == chosen, false));
            }
            WatchUi.pushView(m, new OtherDistrictDelegate(), WatchUi.SLIDE_UP);
            return;
        }
        var favs = Reading.favIds();
        var picker = new WatchUi.CheckboxMenu({:title => name});
        for (var i = 0; i < list.size(); i++) {
            var id = list[i][0];
            picker.addItem(new WatchUi.CheckboxMenuItem(list[i][1], null, id, favs.indexOf(id) >= 0, null));
        }
        WatchUi.pushView(picker, new FavPickerDelegate(dv), WatchUi.SLIDE_UP);
    }

    // A list asked for above has come (ok) or failed. Opens the next step
    // only if the user is still waiting for it in Settings.
    function loaded(ok as Boolean) as Void {
        var w = waitFor;
        waitFor = null;
        if (w == null || menu == null) {
            return;
        }
        if (!ok) {
            toast("No connection");
        } else if (w == :pvs) {
            openProvinces();
        } else if (w == :mainList) {
            if (Districts.pick != null) {
                addDistricts(Districts.names(Districts.pick["pv"] as Number));
            }
        } else if (provMenu != null && Districts.pick != null && Districts.pick["pv"] == w) {
            showDistricts(Districts.pick, waitName);
        }
    }

    function toast(text as String) as Void {
        if (WatchUi has :showToast) {
            WatchUi.showToast(text, null);
        }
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
        Settings.waitFor = null;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class ProvincePickerDelegate extends WatchUi.Menu2InputDelegate {
    private var _here;

    function initialize(here) {
        Menu2InputDelegate.initialize();
        _here = here;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        Settings.openDistricts(item.getId() as Number, item.getLabel());
    }

    function onBack() as Void {
        Settings.provMenu = null;
        Settings.waitFor = null;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class MainPickerDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :other) {
            Settings.pickFor = :main;
            Settings.openProvinces();
            return;
        }
        if (id == :gps) {
            MainLocation.useGps();
        } else {
            MainLocation.useDistrict(id, (item as LocationItem).name);
        }
        Settings.mainMenu = null;
        Settings.updateLabels();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onBack() as Void {
        Settings.mainMenu = null;
        Settings.waitFor = null;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// A district in another province for the main location: back to Settings
// past the province list and the main location picker.
class OtherDistrictDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        MainLocation.useDistrict(item.getId(), (item as LocationItem).name);
        Settings.provMenu = null;
        Settings.mainMenu = null;
        Settings.updateLabels();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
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
    private var _dv as Dictionary;

    function initialize(dv as Dictionary) {
        Menu2InputDelegate.initialize();
        _ids = Reading.favIds().slice(0, null);
        _dv = dv;
    }

    // The item is already ticked or unticked when this is called.
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var box = item as WatchUi.CheckboxMenuItem;
        if (box.isChecked()) {
            if (_ids.size() >= Settings.MAX_FAVS) {
                box.setChecked(false);
                Settings.toast("Up to 5");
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

    // A fetched list holds the new favourites' values; with saved names
    // only, the Favourites page fetches them when it opens.
    private function save() as Void {
        Storage.setValue("favs", _ids);
        Districts.prune();
        Districts.keep(_dv);
        Settings.updateLabels();
        var pm = Settings.provMenu;
        if (pm != null) {
            var pv = _dv["pv"] as Number;
            var i = pm.findItemById(pv);
            if (i >= 0) {
                var r = Reading.load();
                var here = r != null && Reading.isForMain(r) && r["pvId"] == pv;
                pm.getItem(i).setSubLabel(Settings.provLabel(pv, here));
            }
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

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

    // When the one fresh fix asked for on choosing Current location was
    // asked for (0 once it came); the watch may never answer, so after
    // SEEK_SECS it no longer counts as being found.
    var seekAt as Number = 0;
    const SEEK_SECS = 60;

    // For the settings menu: the district in use. In Current location mode,
    // the district GISTDA placed the reading in, "..." while it is being
    // found, "Unavailable" if it could not be.
    function label() as String {
        var m = get();
        if (m != null && "gps".equals(m["mode"])) {
            var r = Reading.load();
            if (r != null && r["place"] != null && Reading.isForMain(r)) {
                return r["place"];
            }
            var seeking = Time.now().value() - seekAt < SEEK_SECS;
            return seeking || Refresh.waiting() ? "..." : "Unavailable";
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
        // Fetch at once, as for a district, so Settings can name the district
        // without waiting for a page to open.
        Refresh.pending = true;
        Refresh.now();
        if (Position has :enableLocationEvents) {
            seekAt = Time.now().value();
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
        seekAt = 0;
        if (isGps() && save(info)) {
            Refresh.pending = true;
            Refresh.now();
        }
        Settings.updateLabels();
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
    const CURRENT = "Current";
    var menu as WatchUi.Menu2? = null;
    // The main location picker while it is open, to update its name.
    var mainMenu as WatchUi.Menu2? = null;
    // The favourites' province list while it is open, and what is being
    // loaded for it: :pvs (the province names) or a province id.
    var provMenu as WatchUi.Menu2? = null;
    var waitFor = null;
    var waitName as String = "";
    // The province and district pickers serve Favourites (:favs) or the
    // main location's "Choose manually" (:main).
    var pickFor = :favs;
    // A full-screen "Loading..." is open, to be replaced by the list.
    var loadingShown as Boolean = false;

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
        if (mainMenu != null && MainLocation.isGps()) {
            mainMenu.getItem(0).setSubLabel(MainLocation.label());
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
        if (r != null && Reading.isForMain(r) && r["pvId"] != null) {
            return r["pvId"];
        }
        // Current location before its first reading: the saved district
        // list's province, so the picker's row names the list it opens.
        var dv = Districts.load();
        return dv != null ? dv["pv"] : null;
    }

    // Current location, or Choose manually (the main location's province on
    // top, then one district); the one in use has its district under it.
    // The watch's own menus: custom drawn rows lagged when swiped fast on the
    // Forerunner 170.
    function openMainPicker() as Void {
        var m = new WatchUi.Menu2({:title => "Main location"});
        var gps = MainLocation.isGps();
        var name = MainLocation.label();
        m.addItem(new WatchUi.MenuItem("Current location", gps ? name : null, :gps, null));
        m.addItem(new WatchUi.MenuItem("Choose manually", gps ? null : name, :other, null));
        mainMenu = m;
        WatchUi.pushView(m, new MainPickerDelegate(), WatchUi.SLIDE_UP);
    }

    // A district row; the main location's says "Current" under its name.
    function districtItem(row as Array, chosen) as WatchUi.MenuItem {
        return new WatchUi.MenuItem(row[1], row[0] == chosen ? CURRENT : null, row[0], null);
    }

    // A row with a tick box. A plain menu, not CheckboxMenu, which adds a
    // "Done" row on touch watches; BACK saves.
    function tickItem(name as String, sub as String?, id, ticked as Boolean) as WatchUi.IconMenuItem {
        return new WatchUi.IconMenuItem(name, sub, id, new TickIcon(ticked), null);
    }

    // Ticks or unticks a tick list row; returns whether it is now ticked.
    function toggle(item as WatchUi.MenuItem) as Boolean {
        var it = item as WatchUi.IconMenuItem;
        var icon = it.getIcon() as TickIcon;
        icon.ticked = !icon.ticked;
        it.setIcon(icon);
        WatchUi.requestUpdate();
        return icon.ticked;
    }

    // Favourites, step 1: the provinces, the main location's first.
    function openFavPicker() as Void {
        pickFor = :favs;
        openProvinces();
    }

    // The main location's province, if the reading says which.
    function herePv() {
        var r = Reading.load();
        return r != null && Reading.isForMain(r) ? r["pvId"] : null;
    }

    // Shows a list: over the "Loading..." screen if it is open, else on top.
    function show(view as WatchUi.Menu2, delegate as WatchUi.Menu2InputDelegate) as Void {
        if (loadingShown) {
            loadingShown = false;
            WatchUi.switchToView(view, delegate, WatchUi.SLIDE_IMMEDIATE);
        } else {
            WatchUi.pushView(view, delegate, WatchUi.SLIDE_UP);
        }
    }

    function openLoading() as Void {
        loadingShown = true;
        WatchUi.pushView(new LoadingView(), new LoadingDelegate(), WatchUi.SLIDE_IMMEDIATE);
    }

    // The provinces, for Favourites or the main location (pickFor).
    function openProvinces() as Void {
        var pvs = Storage.getValue("pvs");
        if (!(pvs instanceof Array)) {
            waitFor = :pvs;
            openLoading();
            Districts.fetchProvinces();
            return;
        }
        pvs = pvs as Array<Array>;
        // For the main location, its own province; for favourites, where the
        // reading is from.
        var here = pickFor == :main ? mainPv() : herePv();
        provMenu = new WatchUi.Menu2({:title => pickFor == :main ? "Province" : "Favourites"});
        if (pickFor == :favs && Reading.favIds().size() > 0) {
            provMenu.addItem(new WatchUi.MenuItem("Chosen", chosenLabel(), :chosen, null));
        }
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
        show(provMenu, new ProvincePickerDelegate(here));
    }

    function chosenLabel() as String {
        return Reading.favIds().size() + " of " + MAX_FAVS;
    }

    // After the favourites change in the given provinces: drop old rows and
    // refresh the labels of those provinces only (all 77 made BACK slow).
    function favsChanged(changed as Array) as Void {
        Districts.prune();
        updateLabels();
        var pm = provMenu;
        if (pm == null) {
            return;
        }
        var i = pm.findItemById(:chosen);
        if (i >= 0) {
            if (Reading.favIds().size() == 0) {
                pm.deleteItem(i);
            } else {
                pm.getItem(i).setSubLabel(chosenLabel());
            }
        }
        var here = herePv();
        for (var k = 0; k < changed.size(); k++) {
            var pv = changed[k] as Number;
            var j = pm.findItemById(pv);
            if (j >= 0) {
                pm.getItem(j).setSubLabel(provLabel(pv, pv == here));
            }
        }
        WatchUi.requestUpdate();
    }

    // A favourite's name: saved with it ("fn"), else from any saved list.
    function favName(id as Number) as String {
        var fn = Storage.getValue("fn");
        if (fn instanceof Dictionary && fn[id] != null) {
            return fn[id];
        }
        var fo = Districts.loadFo();
        for (var i = 0; i < fo.size(); i++) {
            if (fo[i][0] == id) {
                return fo[i][1];
            }
        }
        var lists = [Districts.mainNames(), Districts.names(id / 100)];
        for (var k = 0; k < lists.size(); k++) {
            var l = lists[k];
            if (l != null) {
                for (var i = 0; i < l.size(); i++) {
                    if (l[i][0] == id) {
                        return l[i][1];
                    }
                }
            }
        }
        return id.toString();
    }

    function provinceName(pv as Number) as String {
        var pvs = Storage.getValue("pvs");
        if (pvs instanceof Array) {
            for (var i = 0; i < pvs.size(); i++) {
                if ((pvs[i] as Array)[0] == pv) {
                    return (pvs[i] as Array)[1];
                }
            }
        }
        // Before the province list is fetched: from the reading or "dv".
        var r = Reading.load();
        if (r != null && r["pvId"] == pv && r["pv"] != null) {
            return r["pv"];
        }
        var dv = Districts.load();
        if (dv != null && dv["pv"] == pv && dv["p"] != null) {
            return dv["p"];
        }
        return pv.toString();
    }

    // Every favourite, grouped under its province (the main location's
    // first, then by name), to untick any of them in one place.
    function openChosen() as Void {
        var ids = Reading.favIds();
        var groups = [];
        var seen = [];
        for (var i = 0; i < ids.size(); i++) {
            var pv = ids[i] / 100;
            if (seen.indexOf(pv) < 0) {
                seen.add(pv);
                groups.add([pv, provinceName(pv)]);
            }
        }
        groups = sortByName(groups);
        var here = herePv();
        for (var i = 0; i < groups.size(); i++) {
            if (groups[i][0] == here) {
                var g = groups[i];
                groups.remove(g);
                groups = [g].addAll(groups);
                break;
            }
        }
        // Each row's province goes under its name.
        var m = new WatchUi.Menu2({:title => "Chosen"});
        for (var k = 0; k < groups.size(); k++) {
            var rows = [];
            for (var i = 0; i < ids.size(); i++) {
                if (ids[i] / 100 == groups[k][0]) {
                    rows.add([ids[i], favName(ids[i])]);
                }
            }
            rows = sortByName(rows);
            for (var i = 0; i < rows.size(); i++) {
                m.addItem(tickItem(rows[i][1], groups[k][1], rows[i][0], true));
            }
        }
        WatchUi.pushView(m, new ChosenDelegate(), WatchUi.SLIDE_UP);
    }

    function provLabel(pv as Number, here as Boolean) as String? {
        if (pickFor == :main) {
            return here ? (MainLocation.isGps() ? "You are here" : CURRENT) : null;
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
        openLoading();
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
            // One district, by name; it opens on the current one, which says so.
            var chosen = MainLocation.chosenId();
            var at = 0;
            for (var i = 0; i < list.size(); i++) {
                if (list[i][0] == chosen) {
                    at = i;
                }
            }
            var m = new WatchUi.Menu2({:title => name, :focus => at});
            for (var i = 0; i < list.size(); i++) {
                m.addItem(districtItem(list[i], chosen));
            }
            show(m, new DistrictDelegate());
            return;
        }
        // By name; the Chosen page lists the ticked ones in one place.
        var favs = Reading.favIds();
        var picker = new WatchUi.Menu2({:title => name});
        for (var i = 0; i < list.size(); i++) {
            var id = list[i][0];
            picker.addItem(tickItem(list[i][1], null, id, favs.indexOf(id) >= 0));
        }
        show(picker, new FavPickerDelegate(dv));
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
            if (loadingShown) {
                loadingShown = false;
                WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            }
            toast("No connection");
        } else if (w == :pvs) {
            openProvinces();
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
        if (item.getId() == :chosen) {
            Settings.openChosen();
        } else {
            Settings.openDistricts(item.getId() as Number, item.getLabel());
        }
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
        } else {
            Settings.mainMenu = null;
            MainLocation.useGps();
            Settings.updateLabels();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }

    function onBack() as Void {
        Settings.mainMenu = null;
        Settings.waitFor = null;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// A district for the main location: back to Settings past the province
// list and the main location picker.
class DistrictDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        MainLocation.useDistrict(item.getId(), item.getLabel());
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

class FavPickerDelegate extends WatchUi.Menu2InputDelegate {
    private var _ids as Array;
    private var _dv as Dictionary;

    function initialize(dv as Dictionary) {
        Menu2InputDelegate.initialize();
        _ids = Reading.favIds().slice(0, null);
        _dv = dv;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var on = ((item as WatchUi.IconMenuItem).getIcon() as TickIcon).ticked;
        if (on) {
            _ids.remove(id);
            Settings.toggle(item);
        } else if (_ids.size() >= Settings.MAX_FAVS) {
            Settings.toast("Max 5 reached");
        } else {
            _ids.add(id);
            Settings.toggle(item);
        }
    }

    function onBack() as Void {
        save();
    }

    // A fetched list holds the new favourites' values; with saved names
    // only, the Favourites page fetches them when it opens. Names are saved
    // with the favourites ("fn") for the Chosen page.
    private function save() as Void {
        Storage.setValue("favs", _ids);
        var old = Storage.getValue("fn");
        var fn = {};
        var a = _dv["a"] as Array;
        for (var k = 0; k < _ids.size(); k++) {
            var id = _ids[k];
            if (old instanceof Dictionary && old[id] != null) {
                fn[id] = old[id];
            }
            for (var i = 0; i < a.size(); i++) {
                if (a[i][0] == id) {
                    fn[id] = a[i][1];
                }
            }
        }
        Storage.setValue("fn", fn);
        Districts.keep(_dv);
        Settings.favsChanged([_dv["pv"]]);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// "Loading..." while a list is fetched; replaced by the list (or closed on a
// failure). BACK gives up waiting.
class LoadingView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_SMALL, "Loading...",
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class LoadingDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        Settings.waitFor = null;
        Settings.loadingShown = false;
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        return true;
    }
}

// Untick favourites; saved when leaving. Unticked rows stay until then, so
// a mistake can be ticked again.
class ChosenDelegate extends WatchUi.Menu2InputDelegate {
    private var _off as Array = [];

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (Settings.toggle(item)) {
            _off.remove(item.getId());
        } else {
            _off.add(item.getId());
        }
    }

    function onBack() as Void {
        if (_off.size() > 0) {
            var ids = Reading.favIds();
            var keep = [];
            for (var i = 0; i < ids.size(); i++) {
                if (_off.indexOf(ids[i]) < 0) {
                    keep.add(ids[i]);
                }
            }
            Storage.setValue("favs", keep);
            var changed = [];
            for (var i = 0; i < _off.size(); i++) {
                var pv = _off[i] / 100;
                if (changed.indexOf(pv) < 0) {
                    changed.add(pv);
                }
            }
            Settings.favsChanged(changed);
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// A tick box for a tick list row: filled blue with a tick, or an outline.
class TickIcon extends WatchUi.Drawable {
    var ticked as Boolean;

    function initialize(ticked as Boolean) {
        Drawable.initialize({});
        self.ticked = ticked;
    }

    function draw(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var b = ((w < h ? w : h) * 0.55).toNumber();
        var bx = (w - b) / 2;
        var by = (h - b) / 2;
        if (ticked) {
            dc.setColor(Bands.COLOURS[0], Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(bx, by, b, b, 3);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(3);
            dc.drawLine(bx + b * 0.22, by + b * 0.52, bx + b * 0.42, by + b * 0.72);
            dc.drawLine(bx + b * 0.42, by + b * 0.72, bx + b * 0.8, by + b * 0.3);
        } else {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawRoundedRectangle(bx, by, b, b, 3);
        }
        dc.setPenWidth(1);
    }
}

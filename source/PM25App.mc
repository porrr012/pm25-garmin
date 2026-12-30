import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

(:background)
class BgDelegate extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        Fetcher.request(method(:onReply));
    }

    function onReply(code as Number, body) as Void {
        var r = Fetcher.parse(code, body);
        Schedule.book(r != null ? r["t"] : null);
        Background.exit(r != null ? r : {"fail" => code});
    }
}

(:glance)
class PM25App extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        registerRefresh();
        Districts.migrate();
        MainLocation.updateFromGps();
        return [new DetailView(), new PageDelegate(1)];
    }

    (:glance)
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        registerRefresh();
        return [new PM25GlanceView()];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new BgDelegate()];
    }

    // Data from the background service arrives here, in the foreground.
    function onBackgroundData(data) as Void {
        if (data instanceof Dictionary && data["v"] != null) {
            Reading.apply(data);
        } else {
            Reading.apply(null);
        }
        WatchUi.requestUpdate();
    }

    // Each background run books the next (see Schedule). Here, when the app
    // or glance starts: book one if nothing is booked, if the booking has
    // already passed (a run that did not book the next), or if the old
    // 30-minute repeating timer is still set from an earlier version.
    (:glance)
    function registerRefresh() as Void {
        var b = Background.getTemporalEventRegisteredTime();
        if (!(b instanceof Time.Moment) || b.value() < Time.now().value()) {
            var r = Reading.load();
            Schedule.book(r != null ? r["t"] : null);
        }
    }
}

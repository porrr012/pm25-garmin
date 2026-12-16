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

    // Every 30 minutes (the system allows 5 minutes at the very least).
    (:glance)
    function registerRefresh() as Void {
        if (Background.getTemporalEventRegisteredTime() == null) {
            Background.registerForTemporalEvent(new Time.Duration(30 * 60));
        }
    }
}

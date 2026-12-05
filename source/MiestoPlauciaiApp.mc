import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

(:glance :background)
class MiestoPlauciaiApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        return [new MainView(), new MainDelegate()];
    }

    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new AirGlanceView()];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new RefreshService()];
    }

    // Background refresh result: a new glance summary (see AirData.summary), or null on failure
    function onBackgroundData(data as Application.PersistableType) as Void {
        if (data == null) {
            return; // keep the old summary; its age shows it is getting stale
        }
        try {
            Storage.setValue(Ui.KEY_GLANCE, data);
        } catch (e) {
            return;
        }
        WatchUi.requestUpdate();
    }
}

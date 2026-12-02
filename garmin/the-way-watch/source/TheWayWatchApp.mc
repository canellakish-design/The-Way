// The Way on the watch: a data field for a run (the bike's field is garmin/the-way-field).
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class TheWayWatchApp extends Application.AppBase {
    private var _view as TheWayWatch or Null = null;

    public function initialize() {
        AppBase.initialize();
    }

    public function onStart(state as Dictionary?) as Void {
    }

    public function onStop(state as Dictionary?) as Void {
    }

    public function getInitialView() as [Views] or [Views, InputDelegates] {
        _view = new $.TheWayWatch();
        return [_view as TheWayWatch];
    }

    // lines changed in Garmin Connect: the field takes them at once
    public function onSettingsChanged() as Void {
        if (_view != null) { (_view as TheWayWatch).loadSettings(); }
        WatchUi.requestUpdate();
    }
}

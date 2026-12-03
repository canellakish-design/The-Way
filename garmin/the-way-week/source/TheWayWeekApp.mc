// The Way Week: the training week from intervals.icu (by way of The Way's site) on the watch.
// A glance in the loop; opened, the week top to bottom with a time line through it (source/WeekView.mc).
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class TheWayWeekApp extends Application.AppBase {
    public function initialize() {
        AppBase.initialize();
    }

    public function onStart(state as Dictionary?) as Void {
    }

    public function onStop(state as Dictionary?) as Void {
    }

    public function getInitialView() as [Views] or [Views, InputDelegates] {
        var v = new $.WeekView();
        return [v, new $.WeekDelegate(v)];
    }

    public function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new $.WeekGlance()];
    }
}

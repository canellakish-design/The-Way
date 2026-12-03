// One day of the week, opened from its box: each session's name, then its time, minutes and state.
// Up and down scroll when a day holds more than the screen does; back returns to the week.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class DayView extends WatchUi.View {
    private var _week as Dictionary;
    private var _i as Number;
    public var first as Number = 0;

    public function initialize(week as Dictionary, i as Number) {
        View.initialize();
        _week = week;
        _i = i;
    }

    public function count() as Number {
        return WeekData.sessions(WeekData.day(_week, _i)).size();
    }

    public function onUpdate(dc as Graphics.Dc) as Void {
        var W = dc.getWidth();
        var H = dc.getHeight();
        var cx = W / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var d = WeekData.day(_week, _i);
        var date = WeekData.dateOf(d);
        var today = WeekData.todayIndex(_week, WeekData.todayKey());
        var nowMin = WeekData.nowMinute();

        dc.setColor(_i == today ? WeekData.AMBER : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var y = (H * 0.12).toNumber();
        dc.drawText(cx, y, Graphics.FONT_SMALL, WeekData.dayLong(_i), Graphics.TEXT_JUSTIFY_CENTER);
        y += dc.getFontHeight(Graphics.FONT_SMALL);
        dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, Graphics.FONT_XTINY, date.length() > 0 ? WeekData.monthName(WeekData.monthOf(date)) + " " + WeekData.dayOf(date).toString() : "", Graphics.TEXT_JUSTIFY_CENTER);
        y += dc.getFontHeight(Graphics.FONT_XTINY) + (H * 0.03).toNumber();

        var ss = WeekData.sessions(d);
        if (ss.size() == 0) {
            dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, H / 2, Graphics.FONT_TINY, "Nothing planned", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var w = (W * 0.78).toNumber();
        var nameH = dc.getFontHeight(Graphics.FONT_TINY);
        var metaH = dc.getFontHeight(Graphics.FONT_XTINY);
        for (var j = first; j < ss.size(); j++) {
            if (y + nameH + metaH > H - (H * 0.08).toNumber()) {
                dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, H - (H * 0.1).toNumber(), Graphics.FONT_XTINY, "more below", Graphics.TEXT_JUSTIFY_CENTER);
                break;
            }
            var s = ss[j] as Dictionary;
            var off = WeekData.isOff(s);
            var st = WeekData.stateOf(s, _i, today, nowMin);
            var name = WeekData.str(s, "n");
            var lines = (y + 2 * nameH + metaH < H - (H * 0.12).toNumber()) ? 2 : 1;
            var fitted = Graphics.fitTextToArea(name, Graphics.FONT_TINY, w, nameH * lines, true);
            var shown = (fitted != null) ? fitted as String : name;
            dc.setColor(off ? WeekData.GREY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y, Graphics.FONT_TINY, shown, Graphics.TEXT_JUSTIFY_CENTER);
            y += dc.getTextDimensions(shown, Graphics.FONT_TINY)[1];
            if (!off) {
                var tm = WeekData.num(s, "tm");
                var m = WeekData.num(s, "m");
                var meta = (tm != null) ? WeekData.hmLong(tm) : "any time";
                if (m != null && m > 0) { meta = meta + " · " + m.toString() + " min"; }
                meta = meta + " · " + WeekData.stateWord(st);
                dc.setColor(WeekData.stateColour(st), Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, y, Graphics.FONT_XTINY, meta, Graphics.TEXT_JUSTIFY_CENTER);
                y += metaH;
            }
            y += (H * 0.025).toNumber();
        }
    }
}

class DayDelegate extends WatchUi.BehaviorDelegate {
    private var _v as DayView;

    public function initialize(v as DayView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    public function onNextPage() as Boolean {
        if (_v.first < _v.count() - 1) { _v.first += 1; WatchUi.requestUpdate(); }
        return true;
    }

    public function onPreviousPage() as Boolean {
        if (_v.first > 0) { _v.first -= 1; WatchUi.requestUpdate(); }
        return true;
    }

    public function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}

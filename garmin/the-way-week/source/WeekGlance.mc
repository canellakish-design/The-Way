// The glance: today's next session (or what today held) and the week as seven small boxes, done ones filled,
// today outlined. It reads the week the app last saved; the app asks The Way when it is opened.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class WeekGlance extends WatchUi.GlanceView {
    public function initialize() {
        GlanceView.initialize();
    }

    public function onUpdate(dc as Graphics.Dc) as Void {
        var W = dc.getWidth();
        var H = dc.getHeight();
        var f = Graphics.FONT_XTINY;
        var fh = dc.getFontHeight(f);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        var week = WeekData.saved();
        dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
        if (week == null) {
            dc.drawText(0, H / 2, f, "THE WAY WEEK: open to load", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var wk = week as Dictionary;
        var today = WeekData.todayIndex(wk, WeekData.todayKey());
        var nowMin = WeekData.nowMinute();
        var top = (H - 2 * fh - 14) / 2;
        if (top < 0) { top = 0; }

        // line 1: the next session today, else how today went
        var line = "THE WAY";
        var colour = WeekData.GREY;
        if (today >= 0 && today <= 6) {
            var ss = WeekData.sessions(WeekData.day(wk, today));
            var next = null;
            var left = 0;
            var doneN = 0;
            for (var j = 0; j < ss.size(); j++) {
                var s = ss[j] as Dictionary;
                if (WeekData.isOff(s)) { continue; }
                var st = WeekData.stateOf(s, today, today, nowMin);
                if (st == WeekData.DONE) { doneN++; continue; }
                left++;
                if (next == null) { next = s; }
            }
            if (next != null) {
                var tm = WeekData.num(next, "tm");
                line = ((tm != null) ? WeekData.hm(tm) + " " : "") + WeekData.label(next);
                colour = WeekData.stateColour(WeekData.stateOf(next, today, today, nowMin));
            } else if (doneN > 0) {
                line = "TODAY DONE"; colour = WeekData.GREEN;
            } else {
                line = "TODAY REST";
            }
        }
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, top, f, line, Graphics.TEXT_JUSTIFY_LEFT);

        // line 2: the seven days
        var gap = 4;
        var bw = (W - 6 * gap) / 7;
        if (bw > 34) { bw = 34; }
        var y = top + fh + 6;
        var bh = (fh * 0.6).toNumber();
        for (var i = 0; i < 7; i++) {
            var x = i * (bw + gap);
            var d = WeekData.day(wk, i);
            var real = WeekData.realCount(d);
            if (WeekData.dayDone(d)) {
                dc.setColor(WeekData.GREEN, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(x, y, bw, bh);
            } else {
                var missed = (i < today && real > 0);
                dc.setColor(missed ? WeekData.RED : (real > 0 ? WeekData.GREY : WeekData.DIM), Graphics.COLOR_TRANSPARENT);
                dc.drawRectangle(x, y, bw, bh);
            }
            if (i == today) {
                dc.setColor(WeekData.AMBER, Graphics.COLOR_TRANSPARENT);
                dc.drawRectangle(x - 2, y - 2, bw + 4, bh + 4);
                dc.drawRectangle(x - 1, y - 1, bw + 2, bh + 2);
            }
        }
    }
}

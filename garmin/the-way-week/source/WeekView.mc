// The week, full screen (Harry, Dec 3 2026: "7 boxes. Each box a day", "Top to bottom with an arrow that goes
// thru the schedule", "The arrow need to be time").
// Monday to Sunday stack top to bottom. One time line runs down through them: Monday 12:00 AM at the top of
// Monday's box to Sunday midnight at the foot of Sunday's. Each session sits on the line at its start time, a bar
// as long as its planned minutes, its time to the left and its kind to the right. The arrow's point is now: the
// line above it is light (gone), below it dark (to come). The chosen day sits in the middle of the round screen,
// where it is widest; up and down move a day, and the app opens on today. Select or a tap opens a day.
import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class WeekView extends WatchUi.View {
    public var week as Dictionary or Null = null;
    public var sel as Number = 0;
    public var moved as Boolean = false;        // the wearer moved off today: a fresh week does not move them back
    private var _status as String = "";
    private var _asked as Boolean = false;
    private var _sample as Boolean = false;
    // the last frame's geometry, for taps
    public var pitch as Number = 100;
    public var cy as Number = 200;
    // the box fonts, made once for the screen: Roboto Condensed drawn to size where the watch can (API 4.2),
    // so three sessions fit a box; the built in fonts where it can't
    private var _fonts as Array or Null = null;

    public function initialize() {
        View.initialize();
    }

    public function onShow() as Void {
        if (_asked) { return; }
        _asked = true;
        var s = sampleWeek();
        if (s != null) {
            week = s; _sample = true; _status = "sample week, not your plan";
            placeToday();
            return;
        }
        week = WeekData.saved();
        _status = (week != null) ? "saved " + savedAt() + ", asking The Way" : "asking The Way";
        placeToday();
        ask();
    }

    private function placeToday() as Void {
        if (moved || week == null) { return; }
        var t = WeekData.todayIndex(week as Dictionary, WeekData.todayKey());
        sel = (t < 0) ? 0 : ((t > 6) ? 6 : t);
    }

    public function move(by as Number) as Void {
        var n = sel + by;
        if (n < 0 || n > 6) { return; }
        sel = n; moved = true;
        WatchUi.requestUpdate();
    }

    // ---- the week from The Way, over the phone ----
    private function bridge() as String {
        var v = Application.Properties.getValue("bridge");
        var s = (v instanceof String && v.length() > 0) ? v : "https://thewayforward.netlify.app";
        if ((s.substring(s.length() - 1, s.length()) as String).equals("/")) { s = s.substring(0, s.length() - 1) as String; }
        return s + "/.netlify/functions/api";
    }

    private function ask() as Void {
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "x-the-way-app" => "1" },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(bridge() + "/garmin/week", { "today" => WeekData.todayKey() }, options, method(:onWeek));
    }

    public function onWeek(code as Number, data as Dictionary or String or Null) as Void {
        if (code == 200 && data instanceof Dictionary && data.get("days") instanceof Array) {
            week = data;
            Application.Storage.setValue("week", data as Dictionary<Application.PropertyKeyType, Application.PropertyValueType>);
            Application.Storage.setValue("week_at", Time.now().value());
            var err = data.get("err");
            _status = (err instanceof String) ? err : "";
            placeToday();
        } else {
            var why = (code == 404) ? "The Way has no week yet (site not updated)"
                : ((code < 0) ? "phone not reached" : "The Way answered " + code.toString());
            _status = (week != null) ? why + ", saved " + savedAt() : why;
        }
        WatchUi.requestUpdate();
    }

    private function savedAt() as String {
        var v = Application.Storage.getValue("week_at");
        if (!(v instanceof Number)) { return ""; }
        var m = new Time.Moment(v);
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        var t = WeekData.hm((i.hour as Number) * 60 + (i.min as Number));
        if (WeekData.keyOf(m).equals(WeekData.todayKey())) { return t; }
        var dow = ((i.day_of_week as Number) + 5) % 7;     // Gregorian: 1 Sunday; here 0 Monday
        return WeekData.dayName(dow) + " " + t;
    }

    // ---- drawing ----
    public function onUpdate(dc as Graphics.Dc) as Void {
        var W = dc.getWidth();
        var H = dc.getHeight();
        var cx = W / 2;
        cy = H / 2;
        var R = (W < H ? W : H) / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        if (week == null) {
            dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, Graphics.FONT_TINY, _status, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var wk = week as Dictionary;
        pitch = (H * 0.25).toNumber();
        var bh = pitch - 6;
        var lineX = cx - (W * 0.06).toNumber();
        var today = WeekData.todayIndex(wk, WeekData.todayKey());
        var nowMin = WeekData.nowMinute();

        // the boxes
        for (var i = 0; i < 7; i++) {
            var top = cy + (i - sel) * pitch - bh / 2;
            if (top > H || top + bh < 0) { continue; }
            drawBox(dc, wk, i, top, bh, cx, R, lineX, today, nowMin);
        }

        // the time line through the whole week, light above now and dark below it
        var y0 = cy - sel * pitch - bh / 2 + 4;
        var y1 = cy + (6 - sel) * pitch + bh / 2 - 4;
        var yNow = (today < 0) ? y0 : ((today > 6) ? y1 : yAt(today, nowMin, bh));
        dc.setColor(WeekData.LINE_DONE, Graphics.COLOR_TRANSPARENT);
        if (yNow > y0) { dc.fillRectangle(lineX - 2, y0, 4, yNow - y0); }
        dc.setColor(WeekData.LINE_TO_COME, Graphics.COLOR_TRANSPARENT);
        if (y1 > yNow) { dc.fillRectangle(lineX - 2, yNow, 4, y1 - yNow); }

        // the sessions on the line: a bar from start for the planned minutes
        for (var i = 0; i < 7; i++) {
            var top = cy + (i - sel) * pitch - bh / 2;
            if (top > H || top + bh < 0) { continue; }
            var ss = WeekData.sessions(WeekData.day(wk, i));
            for (var j = 0; j < ss.size(); j++) {
                var s = ss[j] as Dictionary;
                var tm = WeekData.num(s, "tm");
                if (tm == null || WeekData.isOff(s)) { continue; }
                var m = WeekData.num(s, "m");
                var a = yAt(i, tm, bh);
                var b = yAt(i, tm + (m == null ? 0 : m), bh);
                if (b - a < 6) { b = a + 6; }
                dc.setColor(WeekData.stateColour(WeekData.stateOf(s, i, today, nowMin)), Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(lineX - 5, a, 10, b - a, 3);
            }
        }

        // the arrow's point: now
        if (today >= 0 && today <= 6) {
            dc.setColor(WeekData.AMBER, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[lineX - 11, yNow - 16], [lineX + 11, yNow - 16], [lineX, yNow + 1]]);
        }

        // the week at the top, and anything wrong at the foot
        var fh = dc.getFontHeight(Graphics.FONT_XTINY);
        var start = WeekData.str(wk, "start");
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRectangle(0, 0, W, (H * 0.04).toNumber() + fh);
        dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (H * 0.04).toNumber(), Graphics.FONT_XTINY,
            "WEEK OF " + WeekData.monthName(WeekData.monthOf(start)).toUpper() + " " + WeekData.dayOf(start).toString(), Graphics.TEXT_JUSTIFY_CENTER);
        if (_status.length() > 0) {
            var fy = H - (H * 0.05).toNumber() - fh;
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.fillRectangle(0, fy, W, H - fy);
            dc.setColor(_sample ? WeekData.AMBER : WeekData.GREY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, fy, Graphics.FONT_XTINY, fit(dc, _status, Graphics.FONT_XTINY, (W * 0.62).toNumber()), Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // where a minute of a day sits on the line
    private function yAt(i as Number, minute as Number, bh as Number) as Number {
        var top = cy + (i - sel) * pitch - bh / 2;
        if (minute > 1440) { minute = 1440; }
        return top + 4 + (minute * (bh - 8)) / 1440;
    }

    private function drawBox(dc as Graphics.Dc, wk as Dictionary, i as Number, top as Number, bh as Number,
            cx as Number, R as Number, lineX as Number, today as Number, nowMin as Number) as Void {
        var W = dc.getWidth();
        var bottom = top + bh;
        // as wide as the round screen allows at this height (the nearest edge for a box half off the screen)
        var dt = (top - cy).abs();
        var db = (bottom - cy).abs();
        var d = (top < cy && bottom > cy) ? 0 : ((dt < db) ? dt : db);
        if (top > 0 && bottom < cy * 2) { d = (dt > db) ? dt : db; }
        var half = (d < R) ? Math.sqrt(R * R - d * d).toNumber() - 8 : 0;
        var cap = (W * 0.38).toNumber();
        if (half > cap) { half = cap; }
        if (half < (W * 0.2).toNumber()) { half = (W * 0.2).toNumber(); }
        var left = cx - half;
        var right = cx + half;

        var dy = WeekData.day(wk, i);
        var done = WeekData.dayDone(dy);
        if (done) {
            dc.setColor(WeekData.GREEN_FILL, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(left, top, right - left, bh, 10);
        }
        dc.setColor(i == today ? WeekData.AMBER : WeekData.DIM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(i == today ? 4 : 2);
        dc.drawRoundedRectangle(left, top, right - left, bh, 10);
        dc.setPenWidth(1);
        if (i == sel) {      // the chosen day: select opens it
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            var my = top + bh / 2;
            dc.fillPolygon([[right - 14, my - 8], [right - 14, my + 8], [right - 6, my]]);
        }

        // the day, top left
        var date = WeekData.dateOf(dy);
        dc.setColor(i == today ? WeekData.AMBER : WeekData.GREY, Graphics.COLOR_TRANSPARENT);
        var dfs = fontsFor(bh);
        dc.drawText(left + 10, top + 4, dfs[0] as Graphics.FontType, WeekData.dayName(i), Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + 10, top + 2 + dc.getFontHeight(dfs[0] as Graphics.FontType), dfs[2] as Graphics.FontType,
            date.length() > 0 ? WeekData.dayOf(date).toString() : "", Graphics.TEXT_JUSTIFY_LEFT);

        // the sessions: kind to the right of the line at the start time, time to the left
        var ss = WeekData.sessions(dy);
        var n = ss.size();
        var labelX = lineX + 14;
        var labelW = right - 18 - labelX;
        if (n == 0) {
            dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(labelX, top + bh / 2, fontsFor(bh)[1] as Graphics.FontType, "REST", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var fonts = fontsFor(bh);
        var font = fonts[1] as Graphics.FontType;
        var fh = dc.getFontHeight(font);
        if (n * fh > bh - 6) { font = fonts[0] as Graphics.FontType; fh = dc.getFontHeight(font); }
        // a label too long for the box at the larger size takes the smaller one for the whole box
        for (var j = 0; j < n && font != fonts[0]; j++) {
            if (dc.getTextWidthInPixels(WeekData.label(ss[j] as Dictionary), font) > labelW) {
                font = fonts[0] as Graphics.FontType; fh = dc.getFontHeight(font);
            }
        }
        var show = n;
        if (show * fh > bh - 6) { show = (bh - 6) / fh; }
        // each label as near its time as the ones before and after it allow
        var ys = new [show];
        var prev = top + 3;
        for (var j = 0; j < show; j++) {
            var tm = WeekData.num(ss[j] as Dictionary, "tm");
            var want = (tm == null || WeekData.isOff(ss[j] as Dictionary)) ? prev : yAt(i, tm, bh) - fh / 2;
            ys[j] = (want > prev) ? want : prev;
            prev = (ys[j] as Number) + fh;
        }
        var floor = bottom - 3;
        for (var j = show - 1; j >= 0; j--) {
            if ((ys[j] as Number) + fh > floor) { ys[j] = floor - fh; }
            floor = ys[j] as Number;
        }
        for (var j = 0; j < show; j++) {
            var s = ss[j] as Dictionary;
            var y = ys[j] as Number;
            var tm = WeekData.num(s, "tm");
            var off = WeekData.isOff(s);
            var st = WeekData.stateOf(s, i, today, nowMin);
            var text = WeekData.label(s);
            if (j == show - 1 && show < n) { text = text + " +" + (n - show).toString(); }
            dc.setColor(off ? WeekData.GREY : (done ? Graphics.COLOR_WHITE : WeekData.stateColour(st)), Graphics.COLOR_TRANSPARENT);
            dc.drawText(labelX, y, font, fit(dc, text, font, labelW), Graphics.TEXT_JUSTIFY_LEFT);
            if (tm != null && !off) {
                dc.setColor(WeekData.GREY, Graphics.COLOR_TRANSPARENT);
                var tf = fonts[0] as Graphics.FontType;      // times always small, so they clear the day's name
                dc.drawText(lineX - 10, y + (fh - dc.getFontHeight(tf)) / 2, tf, WeekData.hm(tm), Graphics.TEXT_JUSTIFY_RIGHT);
                var yt = yAt(i, tm, bh);
                var yc = y + fh / 2;
                if ((yc - yt).abs() > 3) {
                    dc.setColor(WeekData.DIM, Graphics.COLOR_TRANSPARENT);
                    dc.drawLine(lineX + 6, yt, labelX - 2, yc);
                }
            }
        }
    }

    // [three to a box, two to a box, the day's number]
    private function fontsFor(bh as Number) as Array {
        if (_fonts != null) { return _fonts as Array; }
        var out = [Graphics.FONT_XTINY, Graphics.FONT_XTINY, Graphics.FONT_TINY];
        if (Graphics has :getVectorFont) {
            var sizes = [((bh - 8) * 0.25).toNumber(), ((bh - 8) * 0.30).toNumber(), ((bh - 8) * 0.36).toNumber()];
            var faces = [["RobotoCondensedRegular", "RobotoRegular"], ["RobotoCondensedRegular", "RobotoRegular"], ["RobotoCondensedBold", "RobotoCondensedRegular", "RobotoRegular"]];
            for (var k = 0; k < 3; k++) {
                var f = Graphics.getVectorFont({ :face => faces[k], :size => sizes[k] });
                if (f != null) { out[k] = f; }
            }
        }
        _fonts = out;
        return out;
    }

    // cut text to a width, the way a label is cut on the box
    public static function fit(dc as Graphics.Dc, text as String, font as Graphics.FontType, w as Number) as String {
        if (w <= 0) { return ""; }
        var t = text;
        // whole words off the end first ("WALK 45m TEST" -> "WALK 45m"), then letters
        while (dc.getTextWidthInPixels(t, font) > w) {
            var cut = null;
            for (var k = t.length() - 1; k > 0; k--) {
                if ((t.substring(k, k + 1) as String).equals(" ")) { cut = k; break; }
            }
            if (cut == null) { break; }
            t = t.substring(0, cut as Number) as String;
        }
        while (t.length() > 1 && dc.getTextWidthInPixels(t, font) > w) {
            t = t.substring(0, t.length() - 1) as String;
        }
        return t;
    }
}

class WeekDelegate extends WatchUi.BehaviorDelegate {
    private var _v as WeekView;

    public function initialize(v as WeekView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    public function onNextPage() as Boolean { _v.move(1); return true; }
    public function onPreviousPage() as Boolean { _v.move(-1); return true; }
    public function onSelect() as Boolean { open(_v.sel); return true; }

    // a tap opens the day tapped
    public function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        var f = (xy[1] - _v.cy).toFloat() / _v.pitch;
        var off = (f + (f >= 0 ? 0.5 : -0.5)).toNumber();
        var i = _v.sel + off;
        if (i < 0 || i > 6) { return true; }
        open(i);
        return true;
    }

    private function open(i as Number) as Void {
        var w = _v.week;
        if (w == null) { return; }
        var dv = new DayView(w as Dictionary, i);
        WatchUi.pushView(dv, new DayDelegate(dv), WatchUi.SLIDE_LEFT);
    }
}

// The week as the watch holds it (GET /garmin/week, bridge/week.js), and what the glance and the views share.
// A week: { today, start, days: [ { date: "YYYY-MM-DD", s: [ { k, n, tm, m, d, h, x } ] } x7 ], src, err }
//   k kind (ride, run, walk, lift, other, off), n name, tm start in minutes after midnight or null,
//   m planned minutes or null, d 1 done, h 1 hard, x 1 test.
// Missed, under way and to come are worked out here from the watch's own clock, so a saved week stays right.
import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

(:glance)
module WeekData {
    // colours: the training blocks page's (done green, missed red, today amber), on black
    const AMBER = 0xFFAA00;
    const GREEN = 0x3DDC84;
    const GREEN_FILL = 0x0B3D20;
    const RED = 0xFF5A4E;
    const GREY = 0x9A9A9A;
    const DIM = 0x3A3A3A;
    const LINE_DONE = 0xD0D0D0;
    const LINE_TO_COME = 0x4A4A4A;

    // session states
    const TO_COME = 0;
    const DONE = 1;
    const MISSED = 2;
    const UNDER_WAY = 3;

    function dayName(i as Number) as String {
        return ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"][i] as String;
    }

    function dayLong(i as Number) as String {
        return ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][i] as String;
    }

    function monthName(m as Number) as String {
        return ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][m - 1] as String;
    }

    function keyOf(m as Time.Moment) as String {
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        return (i.year as Number).format("%04d") + "-" + (i.month as Number).format("%02d") + "-" + (i.day as Number).format("%02d");
    }

    function todayKey() as String {
        return keyOf(Time.now());
    }

    function nowMinute() as Number {
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return (i.hour as Number) * 60 + (i.min as Number);
    }

    // "2026-12-03" -> 20261203, so dates compare as numbers
    function keyNum(k as String) as Number {
        if (k.length() < 10) { return 0; }
        var y = (k.substring(0, 4) as String).toNumber();
        var m = (k.substring(5, 7) as String).toNumber();
        var d = (k.substring(8, 10) as String).toNumber();
        if (y == null || m == null || d == null) { return 0; }
        return (y as Number) * 10000 + (m as Number) * 100 + (d as Number);
    }

    function monthOf(k as String) as Number {
        var n = keyNum(k);
        return (n / 100) % 100;
    }

    function dayOf(k as String) as Number {
        return keyNum(k) % 100;
    }

    function saved() as Dictionary or Null {
        var v = Application.Storage.getValue("week");
        return (v instanceof Dictionary) ? v : null;
    }

    function days(week as Dictionary) as Array {
        var d = week.get("days");
        return (d instanceof Array) ? d : [];
    }

    function day(week as Dictionary, i as Number) as Dictionary {
        var all = days(week);
        if (i < 0 || i >= all.size() || !(all[i] instanceof Dictionary)) { return {}; }
        return all[i] as Dictionary;
    }

    function sessions(d as Dictionary) as Array {
        var s = d.get("s");
        return (s instanceof Array) ? s : [];
    }

    function dateOf(d as Dictionary) as String {
        var v = d.get("date");
        return (v instanceof String) ? v : "";
    }

    function str(s as Dictionary, key as String) as String {
        var v = s.get(key);
        return (v instanceof String) ? v : "";
    }

    function num(s as Dictionary, key as String) as Number or Null {
        var v = s.get(key);
        return (v instanceof Number) ? v : null;
    }

    function flag(s as Dictionary, key as String) as Boolean {
        var v = s.get(key);
        if (v instanceof Number) { return v == 1; }
        return false;
    }

    function isOff(s as Dictionary) as Boolean {
        return str(s, "k").equals("off");
    }

    // where today falls in the week: 0 to 6, -1 before it, 7 after it
    function todayIndex(week as Dictionary, today as String) as Number {
        var t = keyNum(today);
        var all = days(week);
        if (all.size() == 0) { return -1; }
        for (var i = 0; i < all.size(); i++) {
            if (keyNum(dateOf(day(week, i))) == t) { return i; }
        }
        return (t > keyNum(dateOf(day(week, all.size() - 1)))) ? 7 : -1;
    }

    function stateOf(s as Dictionary, dayIdx as Number, todayIdx as Number, nowMin as Number) as Number {
        if (flag(s, "d")) { return DONE; }
        if (dayIdx < todayIdx) { return MISSED; }
        if (dayIdx == todayIdx) {
            var tm = num(s, "tm");
            var m = num(s, "m");
            if (tm != null && nowMin >= tm && nowMin < tm + (m == null ? 0 : m)) { return UNDER_WAY; }
        }
        return TO_COME;
    }

    function stateColour(st as Number) as Number {
        if (st == DONE) { return GREEN; }
        if (st == MISSED) { return RED; }
        if (st == UNDER_WAY) { return AMBER; }
        return 0xFFFFFF;
    }

    function stateWord(st as Number) as String {
        if (st == DONE) { return "done"; }
        if (st == MISSED) { return "missed"; }
        if (st == UNDER_WAY) { return "under way"; }
        return "to come";
    }

    // the real sessions of a day (not the "NO RUN" markers)
    function realCount(d as Dictionary) as Number {
        var n = 0;
        var ss = sessions(d);
        for (var i = 0; i < ss.size(); i++) { if (!isOff(ss[i] as Dictionary)) { n++; } }
        return n;
    }

    function dayDone(d as Dictionary) as Boolean {
        var ss = sessions(d);
        var n = 0;
        for (var i = 0; i < ss.size(); i++) {
            var s = ss[i] as Dictionary;
            if (isOff(s)) { continue; }
            if (!flag(s, "d")) { return false; }
            n++;
        }
        return n > 0;
    }

    // "6:00a", "2:20p"
    function hm(min as Number) as String {
        var h = min / 60;
        var ap = (h < 12) ? "a" : "p";
        h = h % 12;
        if (h == 0) { h = 12; }
        return h.toString() + ":" + (min % 60).format("%02d") + ap;
    }

    // "6:00 AM"
    function hmLong(min as Number) as String {
        var h = min / 60;
        var ap = (h < 12) ? " AM" : " PM";
        h = h % 12;
        if (h == 0) { h = 12; }
        return h.toString() + ":" + (min % 60).format("%02d") + ap;
    }

    function kindWord(k as String) as String {
        if (k.equals("ride")) { return "RIDE"; }
        if (k.equals("run")) { return "RUN"; }
        if (k.equals("walk")) { return "WALK"; }
        if (k.equals("lift")) { return "LIFT"; }
        if (k.equals("off")) { return "OFF"; }
        return "SESSION";
    }

    // the short line in a box: "RIDE 65m TEST", "LIFT 45m", "OFF travel day"
    function label(s as Dictionary) as String {
        var k = str(s, "k");
        var out = kindWord(k);
        if (k.equals("off")) {
            var n = str(s, "n");
            var at = n.find(" - ");
            if (at != null) { out = out + " " + (n.substring((at as Number) + 3, n.length()) as String); }
            return out;
        }
        var m = num(s, "m");
        if (m != null && m > 0) { out = out + " " + m.toString() + "m"; }
        if (flag(s, "x")) { out = out + " TEST"; }
        else if (flag(s, "h")) { out = out + " HARD"; }
        return out;
    }
}

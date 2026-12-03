// The simulator build only (sample.jungle): a made up week drawn round the simulator's clock, so the boxes, the
// time line and now can be looked at with no phone and no site. Never the plan; never for the watch.
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

function sampleWeek() as Dictionary or Null {
    var now = Time.now();
    var info = Gregorian.info(now, Time.FORMAT_SHORT);
    var back = ((info.day_of_week as Number) + 5) % 7;          // days since Monday
    var monday = now.subtract(new Time.Duration(back * 86400)) as Time.Moment;
    // [day, kind, name, start minute or -1, minutes]
    var plan = [
        [0, "off", "NO RUN - rest day", -1, 0],
        [1, "ride", "RAMP TEST - sample ride", 360, 65],
        [1, "lift", "LIFT - sample push", 440, 45],
        [2, "run", "EASY RUN - sample jog walk", 540, 25],
        [2, "lift", "LIFT - sample pull", 585, 45],
        [2, "ride", "EASY LONG - sample ride", 795, 150],
        [3, "walk", "RAMP TEST - sample treadmill walk", 860, 45],
        [4, "run", "EASY RUN - sample jog walk", 360, 35],
        [6, "run", "EASY RUN - sample jog walk", 810, 35]
    ];
    var days = [] as Array<Dictionary>;
    for (var i = 0; i < 7; i++) {
        var m = monday.add(new Time.Duration(i * 86400)) as Time.Moment;
        days.add({ "date" => WeekData.keyOf(m), "s" => [] as Array<Dictionary> });
    }
    for (var k = 0; k < plan.size(); k++) {
        var p = plan[k] as Array;
        var i = p[0] as Number;
        var tm = p[3] as Number;
        var s = { "k" => p[1], "n" => p[2], "tm" => (tm < 0 ? null : tm), "m" => p[4],
            "d" => (i < back ? 1 : 0), "h" => 0, "x" => ((p[2] as String).find("TEST") != null ? 1 : 0) };
        ((days[i] as Dictionary)["s"] as Array<Dictionary>).add(s);
    }
    var wed = (days[2] as Dictionary)["s"] as Array<Dictionary>;
    if (wed.size() > 1) { (wed[1] as Dictionary).put("d", 0); }       // one missed session to show red
    return { "v" => 1, "today" => WeekData.keyOf(now), "start" => WeekData.keyOf(monday), "days" => days, "src" => "sample", "err" => null };
}

// The Way on the watch, for a run. The Edge field's specs (garmin/the-way-field), made for a round screen
// and a glance: nothing to press or scroll mid run. Put it on a one-field page of the Run profile.
//   - buckets LOW / HIGH / PEAK by heart rate (the Edge goes by power; a run goes by heart rate), each bar
//     the time run in it, out of the plan when The Way sends one; the bucket now is lit, and the ring and
//     the heart rate take its colour
//   - heart rate, big, in the bucket's colour
//   - pace (the run's version of the Edge's watts tile), in the watch's own units
//   - decoupling from 20 minutes: speed per beat, first half against second (the Edge uses power per beat)
//   - on plan %, time, minutes above the VT2 line, the next calendar event
// No health numbers in this file: the lines are app settings (0 = not set) or come from The Way at the start.
import Toybox.Activity;
import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

class TheWayWatch extends WatchUi.DataField {
    private const BATCH_S = 30;
    private const KEEP_MAX = 900;        // unsent seconds kept while the phone is away (only when sending is on)
    private const RETRY_S = 15;
    // the same colours as the Edge: blue / amber / red, apart for red-green colour blindness
    private const C_LOW = 0x0099FF;
    private const C_HIGH = 0xFFAA00;
    private const C_PEAK = 0xE00000;
    private const C_DEC_GREEN = 0x22BB44;
    private const C_DEC_YELLOW = 0xFFDD00;
    private const C_DEC_RED = 0xE00000;
    private const DEC_SKIP_MIN = 10;     // warm-up minutes left out of decoupling

    // the lines: the watch's settings win (run lines), then The Way's, else none (buckets stay dark)
    private var _setVt1 as Number = 0;
    private var _setVt2 as Number = 0;
    private var _wayVt1 as Number = 0;
    private var _wayVt2 as Number = 0;
    private var _vt1 as Number = 0;
    private var _vt2 as Number = 0;
    private var _record as Boolean = false;
    private var _colLow as Number = C_LOW;
    private var _colHigh as Number = C_HIGH;
    private var _colPeak as Number = C_PEAK;

    // the plan, from The Way
    private var _sessionName as String or Null = null;
    private var _workoutId as String or Null = null;
    private var _steps as Array = [];
    private var _sessionAsked as Boolean = false;
    private var _planFromBridge as Boolean = false;
    private var _hasPlan as Boolean = false;
    private var _planLow as Number = 0;
    private var _planHigh as Number = 0;
    private var _planPeak as Number = 0;
    private var _nextAt as Number = 0;
    private var _nextTitle as String or Null = null;

    // the run
    private var _runId as Number = 0;
    private var _t as Array<Number> = [];
    private var _p as Array<Number or Null> = [];
    private var _h as Array<Number or Null> = [];
    private var _c as Array<Number or Null> = [];
    private var _s as Array<Float or Null> = [];
    private var _lastT as Number = -1;
    private var _inflight as Number = 0;
    private var _inflightT as Array<Number> = [];
    private var _inflightP as Array<Number or Null> = [];
    private var _inflightH as Array<Number or Null> = [];
    private var _inflightC as Array<Number or Null> = [];
    private var _inflightS as Array<Float or Null> = [];
    private var _sending as Boolean = false;
    private var _done as Boolean = false;
    private var _sentSeconds as Number = 0;
    private var _lastOkAt as Number = 0;
    private var _lastCode as Number = 0;
    private var _nextSendAt as Number = 0;

    // now
    private var _hr as Number or Null = null;
    private var _speed as Float or Null = null;    // m/s
    private var _timerS as Number = 0;
    private var _running as Boolean = false;
    private var _aboveS as Number = 0;
    private var _lowS as Number = 0;
    private var _highS as Number = 0;
    private var _peakS as Number = 0;
    private var _plannedS as Number = 0;
    private var _onPlanS as Number = 0;
    private var _minV as Array<Number> = [];       // per minute: speed (cm/s) sums,
    private var _minH as Array<Number> = [];       //   heart rate sums,
    private var _minN as Array<Number> = [];       //   samples with both

    public function initialize() {
        DataField.initialize();
        loadSettings();
    }

    public function loadSettings() as Void {
        var v;
        v = Application.Properties.getValue("vt1_hr"); _setVt1 = (v instanceof Number) ? v : 0;
        v = Application.Properties.getValue("vt2_hr"); _setVt2 = (v instanceof Number) ? v : 0;
        v = Application.Properties.getValue("record"); _record = (v instanceof Boolean) ? v : false;
        pickLines();
    }

    private function pickLines() as Void {
        _vt1 = (_setVt1 > 0) ? _setVt1 : _wayVt1;
        _vt2 = (_setVt2 > 0) ? _setVt2 : _wayVt2;
    }

    private function bridge() as String {
        var v = Application.Properties.getValue("bridge");
        var s = (v instanceof String) ? v : "https://thewayforward.netlify.app";
        var tail = (s.length() > 0) ? s.substring(s.length() - 1, s.length()) : null;
        if (tail != null && tail.equals("/")) { s = s.substring(0, s.length() - 1) as String; }
        return s + "/.netlify/functions/api";
    }

    // ---- the plan: asked once, when the run starts (a read; nothing is sent unless sending is on) ----
    private function askSession() as Void {
        if (_sessionAsked) { return; }
        _sessionAsked = true;
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "x-the-way-app" => "1" },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(bridge() + "/garmin/session/today", null, options, method(:onSession));
    }

    public function onSession(code as Number, data as Dictionary or String or Null) as Void {
        if (code != 200 || !(data instanceof Dictionary)) { return; }
        var name = data.get("name");
        if (name instanceof String) { _sessionName = name; }
        var wid = data.get("workout_id");
        if (wid instanceof String) { _workoutId = wid; }
        var vt2 = data.get("vt2_hr");
        if (vt2 instanceof Number) { _wayVt2 = vt2; }
        var steps = data.get("steps");
        if (steps instanceof Array) { _steps = steps; }
        var lines = data.get("lines");
        if (lines instanceof Dictionary) {
            var v;
            v = lines.get("vt1_hr"); if (v instanceof Number) { _wayVt1 = v; }
            v = lines.get("vt2_hr"); if (v instanceof Number) { _wayVt2 = v; }
            // the watt lines are the bike's: a run never uses them
        }
        pickLines();
        var colours = data.get("colours");
        if (colours instanceof Dictionary) {
            var c;
            c = hexColour(colours.get("low") as Object or Null);  if (c != null) { _colLow = c; }
            c = hexColour(colours.get("high") as Object or Null); if (c != null) { _colHigh = c; }
            c = hexColour(colours.get("peak") as Object or Null); if (c != null) { _colPeak = c; }
        }
        if (data.hasKey("buckets_plan")) {
            var bp = data.get("buckets_plan");
            if (bp instanceof Dictionary) {
                var lo = bp.get("low"); var hi = bp.get("high"); var pk = bp.get("peak");
                _planLow = (lo instanceof Number) ? lo : 0;
                _planHigh = (hi instanceof Number) ? hi : 0;
                _planPeak = (pk instanceof Number) ? pk : 0;
                _hasPlan = (_planLow + _planHigh + _planPeak) > 0;
            } else {
                _hasPlan = false;
            }
            _planFromBridge = true;
        }
        var nx = data.get("next_event");
        if (nx instanceof Dictionary) {
            var at = nx.get("start");
            if (at instanceof Number) { _nextAt = at; }
            var ti = nx.get("title");
            if (ti instanceof String) { _nextTitle = ti; }
        }
    }

    // ---- each second ----
    public function compute(info as Activity.Info) as Void {
        _hr = info.currentHeartRate;
        _speed = info.currentSpeed;
        var running = (info.timerState != null) && (info.timerState == Activity.TIMER_STATE_ON);
        _running = running;
        var tt = info.timerTime;
        if (tt == null) { return; }
        _timerS = tt / 1000;
        if (!running) { return; }
        if (_runId == 0) { startRun(); }
        var t = _timerS;
        if (t <= _lastT) { return; }
        _lastT = t;
        if (_hr != null && _vt2 > 0 && _hr >= _vt2) { _aboveS++; }
        var z = zoneOf(_hr);
        if (z == 0) { _lowS++; } else if (z == 1) { _highS++; } else if (z == 2) { _peakS++; }
        var st = stepNow();
        if (st != null) {
            var pz = stepZone(st);
            if (pz >= 0) { _plannedS++; if (z == pz) { _onPlanS++; } }
        }
        if (_speed != null && _hr != null && _hr > 0 && _speed > 0.5) {
            var mi = t / 60;
            while (_minN.size() <= mi) { _minV.add(0); _minH.add(0); _minN.add(0); }
            _minV[mi] = _minV[mi] + (_speed * 100).toNumber(); _minH[mi] = _minH[mi] + _hr; _minN[mi] = _minN[mi] + 1;
        }
        if (!_record) { return; }
        _t.add(t); _p.add(info.currentPower); _h.add(_hr); _c.add(info.currentCadence);
        _s.add(_speed == null ? null : _speed * 3.6);
        while (_t.size() > KEEP_MAX) { _t = _t.slice(1, null); _p = _p.slice(1, null); _h = _h.slice(1, null); _c = _c.slice(1, null); _s = _s.slice(1, null); }
        if (t >= _nextSendAt) { send(false); }
    }

    private function startRun() as Void {
        _runId = Time.now().value();
        _t = []; _p = []; _h = []; _c = []; _s = [];
        _lastT = -1; _aboveS = 0; _lowS = 0; _highS = 0; _peakS = 0; _sentSeconds = 0;
        _plannedS = 0; _onPlanS = 0; _minV = []; _minH = []; _minN = [];
        _done = false; _nextSendAt = BATCH_S;
        askSession();
    }

    public function onTimerStart() as Void {
        if (_runId == 0) { startRun(); }
    }

    public function onTimerStop() as Void {
        send(false);
    }

    public function onTimerReset() as Void {
        _done = true;
        send(true);
        _runId = 0;
        _sessionAsked = false;
    }

    // ---- sending: only with "Send the run to The Way" on ----
    private function send(force as Boolean) as Void {
        if (!_record || _runId == 0 || _sending) { return; }
        if (_t.size() == 0 && !force) { return; }
        _inflightT = _t; _inflightP = _p; _inflightH = _h; _inflightC = _c; _inflightS = _s;
        _inflight = _t.size();
        _t = []; _p = []; _h = []; _c = []; _s = [];
        var params = {
            "id" => _runId,
            "device" => "watch-run",
            "t" => _inflightT, "p" => _inflightP, "h" => _inflightH, "c" => _inflightC, "s" => _inflightS,
            "done" => _done
        };
        if (_sessionName != null) { params.put("name", _sessionName); }
        if (_workoutId != null) { params.put("workout_id", _workoutId); }
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => { "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON, "x-the-way-app" => "1" },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        _sending = true;
        _nextSendAt = _timerS + BATCH_S;
        Communications.makeWebRequest(bridge() + "/garmin/ride", params, options, method(:onSent));
    }

    public function onSent(code as Number, data as Dictionary or String or Null) as Void {
        _sending = false;
        _lastCode = code;
        if (code == 200) {
            _sentSeconds += _inflight;
            _lastOkAt = Time.now().value();
        } else {
            _t = _inflightT.addAll(_t); _p = _inflightP.addAll(_p); _h = _inflightH.addAll(_h); _c = _inflightC.addAll(_c); _s = _inflightS.addAll(_s);
            _nextSendAt = _timerS + RETRY_S;
        }
        _inflight = 0;
        _inflightT = []; _inflightP = []; _inflightH = []; _inflightC = []; _inflightS = [];
    }

    // ---- the plan's step now ----
    private function stepNow() as Array or Null {
        for (var i = 0; i < _steps.size(); i++) {
            var st = _steps[i] as Array;
            if (st.size() < 5) { continue; }
            var start = st[0] as Number; var dur = st[1] as Number;
            if (_timerS >= start && _timerS < start + dur) { return st; }
        }
        return null;
    }

    // ---- the buckets, by heart rate: 0 low, 1 high, 2 peak, -1 no heart rate or no lines ----
    private function zoneOf(hr as Number or Null) as Number {
        if (hr == null || _vt1 <= 0 || _vt2 <= 0) { return -1; }
        if (hr >= _vt2) { return 2; }
        if (hr >= _vt1) { return 1; }
        return 0;
    }

    // a planned step's bucket from its heart-rate band; a watts-only step (the bike's) fills none on a run
    private function stepZone(st as Array) as Number {
        var lo = st[3] as Number; var hi = st[4] as Number;
        if (hi > 0) { return zoneOf((lo + hi) / 2); }
        return -1;
    }

    private function planned(upTo as Number) as Array<Number> {
        var out = [0, 0, 0] as Array<Number>;
        for (var i = 0; i < _steps.size(); i++) {
            var st = _steps[i] as Array;
            if (st.size() < 5) { continue; }
            var z = stepZone(st);
            if (z < 0) { continue; }
            var start = st[0] as Number; var dur = st[1] as Number;
            var d = dur;
            if (upTo >= 0) {
                d = upTo - start;
                if (d > dur) { d = dur; }
                if (d < 0) { d = 0; }
            }
            out[z] = out[z] + d;
        }
        return out;
    }

    // decoupling so far: speed per beat, first half against second, in %; from 20 minutes
    private function decoupling() as Float or Null {
        var n = _minN.size();
        if (_timerS < 1200 || n < DEC_SKIP_MIN + 10) { return null; }
        var half = DEC_SKIP_MIN + (n - DEC_SKIP_MIN) / 2;
        var v1 = 0; var h1 = 0; var v2 = 0; var h2 = 0;
        for (var i = DEC_SKIP_MIN; i < n; i++) {
            if (i < half) { v1 += _minV[i]; h1 += _minH[i]; } else { v2 += _minV[i]; h2 += _minH[i]; }
        }
        if (h1 <= 0 || h2 <= 0 || v1 <= 0) { return null; }
        var ef1 = v1.toFloat() / h1; var ef2 = v2.toFloat() / h2;
        return (ef1 - ef2) / ef1 * 100.0;
    }

    // ---- words and numbers ----
    private function colourOf(z as Number, none as Number) as Number {
        if (z == 0) { return _colLow; }
        if (z == 1) { return _colHigh; }
        if (z == 2) { return _colPeak; }
        return none;
    }

    private function paceText() as String {
        if (_speed == null || _speed < 0.5) { return "--:--"; }
        var metres = (System.getDeviceSettings().paceUnits == System.UNIT_STATUTE) ? 1609.344 : 1000.0;
        var sec = (metres / (_speed as Float)).toNumber();
        if (sec >= 3600) { return "--:--"; }
        return mmss(sec);
    }

    private function hexColour(s as Object or Null) as Number or Null {
        if (!(s instanceof String)) { return null; }
        var str = s as String;
        if (str.length() != 7) { return null; }
        var hex = str.substring(1, 7);
        if (hex == null) { return null; }
        return (hex as String).toNumberWithBase(16);
    }

    private function hms(sec as Number) as String {
        if (sec < 3600) { return mmss(sec); }
        var hh = sec / 3600; var m = (sec % 3600) / 60; var s = sec % 60;
        return hh.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
    }

    private function mmss(sec as Number) as String {
        var m = sec / 60; var s = sec % 60;
        return m.format("%d") + ":" + s.format("%02d");
    }

    private function fitFont(dc as Dc, s as String, maxW as Number, maxH as Number) as Graphics.FontDefinition {
        var fonts = [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD,
                     Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL] as Array<Graphics.FontDefinition>;
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getTextWidthInPixels(s, fonts[i]) <= maxW && dc.getFontHeight(fonts[i]) <= maxH) { return fonts[i]; }
        }
        return Graphics.FONT_XTINY;
    }

    private function cut(s as String, n as Number) as String {
        return (s.length() > n) ? s.substring(0, n) as String : s;
    }

    // a label over a value, centred on cx; on a fill (bgc >= 0) the ink is black, white on red
    private function cell(dc as Dc, cx as Number, y as Number, cw as Number, ch as Number, label as String,
                          value as String, fg as Number, dim as Number, bgc as Number) as Void {
        var lh = dc.getFontHeight(Graphics.FONT_XTINY);
        if (bgc >= 0) {
            dc.setColor(bgc, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx - cw / 2, y, cw, ch, 10);
            fg = (bgc == C_DEC_RED) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
            dim = fg;
        }
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_CENTER);
        var f = fitFont(dc, value, cw - 8, ch - lh);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y + lh + (ch - lh) / 2, f, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // three bars across the top: time run in each bucket out of the plan; the number under each is what is left
    private function drawBuckets(dc as Dc, cx as Number, top as Number, d as Number, fg as Number, dim as Number, cur as Number) as Void {
        var done = [_lowS, _highS, _peakS] as Array<Number>;
        var plan = planned(-1);
        var due = planned(_timerS);
        if (_planFromBridge) {
            if (_hasPlan) { plan = [_planLow, _planHigh, _planPeak] as Array<Number>; }
            else { plan = [0, 0, 0] as Array<Number>; due = [0, 0, 0] as Array<Number>; }
        }
        var names = ["LOW", "HIGH", "PEAK"] as Array<String>;
        var cols = [_colLow, _colHigh, _colPeak] as Array<Number>;
        var ink = [Graphics.COLOR_BLACK, Graphics.COLOR_BLACK, Graphics.COLOR_WHITE] as Array<Number>;
        var planAll = plan[0] + plan[1] + plan[2];
        var xh = dc.getFontHeight(Graphics.FONT_XTINY);
        var bw = d * 17 / 100;
        var step = d * 25 / 100;
        var barTop = top + xh + 2;
        var hBar = d * 7 / 100;
        var bot = barTop + hBar;
        for (var i = 0; i < 3; i++) {
            var bx = cx + (i - 1) * step;
            var x = bx - bw / 2;
            var full = plan[i];
            if (full <= 0) { full = (planAll > _timerS) ? planAll : _timerS; }
            if (full <= 0) { full = 1; }
            if (i == cur) {
                dc.setColor(cols[i], Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, top, bw, xh, 4);
                dc.setColor(ink[i], Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
            }
            dc.drawText(bx, top, Graphics.FONT_XTINY, names[i], Graphics.TEXT_JUSTIFY_CENTER);
            var f = done[i] * bw / full;           // the bars fill left to right
            if (f > bw) { f = bw; }
            if (f > 0) {
                dc.setColor(cols[i], Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(x, barTop, f, hBar);
            }
            dc.setColor((i == cur) ? cols[i] : dim, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth((i == cur) ? 4 : 2);
            dc.drawRectangle(x, barTop, bw, hBar);
            if (planAll > 0 && plan[i] > 0) {
                var dx = x + due[i] * bw / plan[i];
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(3);
                dc.drawLine(dx, barTop - 3, dx, bot + 3);
            }
            dc.setPenWidth(1);
            var big = mmss(done[i]);
            if (planAll > 0 && plan[i] > 0) {
                var left = plan[i] - done[i];
                big = (left >= 0) ? mmss(left) : "+" + mmss(-left);
            }
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(bx, bot + 2, Graphics.FONT_SMALL, big, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function syncWord() as String {
        if (_runId == 0) { return "The Way: ready"; }
        if (_sending) { return "The Way: sending"; }
        if (_lastOkAt > 0) { return "The Way: " + hms(_sentSeconds) + " kept"; }
        if (_lastCode < 0) { return "The Way: no phone"; }
        if (_lastCode > 0) { return "The Way: " + _lastCode.format("%d"); }
        return "The Way: waiting";
    }

    // ---- the screen ----
    public function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth(); var h = dc.getHeight();
        var bg = getBackgroundColor();
        var fg = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        var dim = (bg == Graphics.COLOR_BLACK) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_DK_GRAY;
        dc.setColor(fg, bg);
        dc.clear();
        var z = zoneOf(_hr);
        var zc = colourOf(z, fg);
        var hrS = (_hr == null) ? "--" : (_hr as Number).format("%d");
        var d = (w < h) ? w : h;
        var cx = w / 2;

        if (d < 200) {
            // a smaller slot on a multi-field page: heart rate in the bucket's colour, pace under it
            dc.setColor(zc, Graphics.COLOR_TRANSPARENT);
            var fh = fitFont(dc, hrS, w * 80 / 100, h * 60 / 100);
            dc.drawText(cx, h * 40 / 100, fh, hrS, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 82 / 100, Graphics.FONT_SMALL, paceText(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        // the full round screen, drawn in a d x d square (centred if the slot is not square)
        var y0 = (h - d) / 2;
        var xh = dc.getFontHeight(Graphics.FONT_XTINY);

        // the ring: the bucket now, readable from the corner of an eye
        if (z >= 0) {
            dc.setColor(zc, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(d / 28);
            dc.drawCircle(cx, y0 + d / 2, d / 2 - d / 56);
            dc.setPenWidth(1);
        }

        // top line: the session's name before the run; on plan % once a plan is being run
        var topLine = (_sessionName != null) ? cut(_sessionName as String, 18) : "The Way";
        if (_running && _plannedS > 0) { topLine = "on plan " + (_onPlanS * 100 / _plannedS).format("%d") + "%"; }
        else if (_vt1 <= 0 || _vt2 <= 0) { topLine = "lines not set"; }
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y0 + d * 6 / 100, Graphics.FONT_XTINY, topLine, Graphics.TEXT_JUSTIFY_CENTER);

        // the buckets
        drawBuckets(dc, cx, y0 + d * 6 / 100 + xh + 2, d, fg, dim, _running ? z : -1);

        // heart rate, big, in the bucket's colour
        var hrTop = y0 + d * 36 / 100;
        var hrH = d * 25 / 100;
        var fh = fitFont(dc, hrS, d * 50 / 100, hrH);
        dc.setColor(zc, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, hrTop + hrH / 2, fh, hrS, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // pace | decoupling
        var rowA = y0 + d * 62 / 100;
        var rowAH = d * 15 / 100;
        var dec = decoupling();
        var decS = "--";
        var decBg = -1;
        if (dec != null) {
            var dv = dec as Float;
            if (dv > -0.05 && dv < 0.05) { dv = 0.0; }
            decS = dv.format("%.1f");
            decBg = (dv > 10.0) ? C_DEC_RED : ((dv >= 5.0) ? C_DEC_YELLOW : C_DEC_GREEN);
        }
        var paceLabel = (System.getDeviceSettings().paceUnits == System.UNIT_STATUTE) ? "pace /mi" : "pace /km";
        cell(dc, cx - d * 18 / 100, rowA, d * 34 / 100, rowAH, paceLabel, paceText(), fg, dim, -1);
        cell(dc, cx + d * 18 / 100, rowA, d * 30 / 100, rowAH, "dec %", decS, fg, dim, decBg);

        // time | minutes above the VT2 line
        var rowB = y0 + d * 78 / 100;
        var rowBH = d * 11 / 100;
        cell(dc, cx - d * 15 / 100, rowB, d * 28 / 100, rowBH, "time", hms(_timerS), fg, dim, -1);
        cell(dc, cx + d * 15 / 100, rowB, d * 26 / 100, rowBH, "above VT2", mmss(_aboveS), fg, dim, -1);

        // bottom: the next event, or the site's trouble when sending is on
        var bottom = "";
        if (_nextAt > 0) {
            var left = _nextAt - Time.now().value();
            if (left < 0) { left = 0; }
            var t = (_nextTitle != null) ? cut(_nextTitle as String, 10) : "next";
            bottom = t + " " + ((left > 0) ? ("-" + hms(left)) : "now");
        }
        if (_record && _runId != 0) {
            var ok = (_lastOkAt > 0) && (Time.now().value() - _lastOkAt < 120);
            if (!ok && _lastCode != 0) { bottom = syncWord(); }
        }
        dc.setColor(dim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y0 + d * 90 / 100, Graphics.FONT_XTINY, bottom, Graphics.TEXT_JUSTIFY_CENTER);
    }
}

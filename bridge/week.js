// ============================================================
// week.js — the training week for The Way Week on the watch (garmin/the-way-week, Harry, 3 Dec 2026:
// "For the way. 7 boxes. Each box a day." then "Top to bottom with an arrow that goes thru the schedule"
// and "The arrow need to be time").
//
//   GET /garmin/week?today=YYYY-MM-DD   Monday to Sunday of the week holding that day (the watch sends its own
//                                       date; without it, today in the site's zone)
//
// Read only. The planned sessions come live from the intervals.icu calendar (category WORKOUT, any sport) and are
// marked done when an activity matches them: one intervals.icu paired with the session, else an activity that day
// of the same family not already counted (the matching of bridge/blocks.js on branch training-blocks).
// Small on purpose (the watch holds it): per day, each session as
//   { k: kind (ride, run, walk, lift, other, off), n: name, tm: start in minutes after midnight or null,
//     m: planned minutes or null, d: 1 done, h: 1 hard, x: 1 test }
// The watch works out missed, today and to come from its own clock, so a saved week stays right.
// "NO RUN - travel day" style entries come through as kind off: a marker on the day, not a session.
// On the PC only, THE_WAY_PLAN_FIXTURE may name a JSON file { events: [...], activities: [...] } in intervals.icu's
// own shape (the same switch as training-blocks): never read on Netlify.
// ============================================================
const tz = require('./tz');

const isKey = s => /^\d{4}-\d{2}-\d{2}$/.test(String(s || ''));
const envStr = k => (process.env[k] || '').trim().replace(/^['"]|['"]$/g, '');
const BASE = 'https://intervals.icu/api/v1';

const TEST = /\btest\b/i;
const HARD = /^(hard|vo2|threshold|race)\b|\bvo2\b|40\/20|threshold/i;
const OFF = /^no\b/i;
function kindOf(type, name) {
  const t = String(type || ''), n = String(name || '');
  if (OFF.test(n)) return 'off';
  if (/weight|strength/i.test(t) || /^lift\b/i.test(n)) return 'lift';
  if (/walk|hike/i.test(t) || /\bwalk\b/i.test(n) && !/jog/i.test(n)) return 'walk';
  if (/run/i.test(t)) return 'run';
  if (/ride|cycl|bike/i.test(t)) return 'ride';
  return 'other';
}
const FAMILY = { ride: /ride|cycl|bike/i, run: /run|walk|hike/i, walk: /run|walk|hike/i, lift: /weight|strength|workout/i, other: /./ };
const dateOf = e => String(e.start_date_local || '').slice(0, 10);
const minuteOf = e => {
  const t = String(e.start_date_local || '').slice(11, 16);
  if (!/^\d{2}:\d{2}$/.test(t)) return null;
  const m = (+t.slice(0, 2)) * 60 + (+t.slice(3, 5));
  return m > 0 ? m : null;                 // midnight means "some time that day" in intervals.icu
};

// Monday of the week holding the day (dates as keys, no clock involved)
function mondayOf(key) {
  const [y, m, d] = key.split('-').map(Number);
  const dow = new Date(Date.UTC(y, m - 1, d)).getUTCDay();   // 0 Sunday
  return tz.shiftKey(key, dow === 0 ? -6 : 1 - dow);
}

// the week, worked out from the raw intervals.icu events and activities
function weekOf(today, events, acts) {
  const start = mondayOf(today), end = tz.shiftKey(start, 6);
  const used = new Set();
  const inWeek = (events || []).filter(e => { const d = dateOf(e); return d >= start && d <= end &&
    String(e.category || 'WORKOUT').toUpperCase() === 'WORKOUT'; })
    .sort((a, b) => String(a.start_date_local) < String(b.start_date_local) ? -1 : 1);
  const days = [];
  for (let i = 0; i < 7; i++) days.push({ date: tz.shiftKey(start, i), s: [] });
  for (const e of inWeek) {
    const date = dateOf(e), name = String(e.name || 'Session').slice(0, 48), k = kindOf(e.type, name);
    const row = { k, n: name, tm: minuteOf(e), m: e.moving_time ? Math.round(e.moving_time / 60) : null, d: 0, h: 0, x: 0 };
    if (k !== 'off') {
      let done = (acts || []).find(a => String(a.paired_event_id || '') === String(e.id) && !used.has(a.id));
      if (!done) done = (acts || []).find(a => !used.has(a.id) && dateOf(a) === date && !a.paired_event_id && FAMILY[k].test(String(a.type || '')));
      if (done) { used.add(done.id); row.d = 1; }
      row.x = TEST.test(name) ? 1 : 0;
      row.h = !row.x && HARD.test(name) ? 1 : 0;
    }
    days[(Date.parse(date) - Date.parse(start)) / 864e5].s.push(row);
  }
  return { v: 1, today, start, days };
}

function fixture() {
  const f = envStr('THE_WAY_PLAN_FIXTURE');
  if (!f || require('./storage').ON_NETLIFY) return null;
  try { return JSON.parse(require('fs').readFileSync(f, 'utf8')); } catch (e) { return null; }
}

async function icu(path, opts) {
  const I = require('./intervals');
  const r = await ((opts && opts.fetch) || fetch)(`${BASE}/athlete/${encodeURIComponent(envStr('INTERVALS_ICU_ATHLETE_ID'))}${path}`, { headers: I.headers() });
  if (!r.ok) throw new Error('intervals.icu ' + r.status);
  const j = await r.json();
  return Array.isArray(j) ? j : [];
}

async function weekView(opts) {
  const o = opts || {};
  const today = isKey(o.today) ? o.today : tz.todayKey();
  const start = mondayOf(today), end = tz.shiftKey(start, 6);
  const fx = fixture();
  if (fx) return Object.assign(weekOf(today, fx.events, fx.activities), { src: 'fixture', err: null });
  if (!require('./intervals').configured()) return Object.assign(weekOf(today, [], []), { src: 'none', err: 'intervals.icu is not connected' });
  try {
    const events = await icu(`/events?oldest=${start}&newest=${end}&category=WORKOUT`, o);
    // activities only up to today: nothing later can be done yet
    const acts = today >= start ? await icu(`/activities?oldest=${start}&newest=${today < end ? today : end}`, o) : [];
    return Object.assign(weekOf(today, events, acts), { src: 'intervals', err: null });
  } catch (e) {
    return Object.assign(weekOf(today, [], []), { src: 'intervals', err: e.message.slice(0, 80) });
  }
}

function attach(app) {
  const { auth } = require('./fuel-log');
  app.get('/garmin/week', async (req, res) => { if (!auth(req, res)) return;
    try { res.json(await weekView({ today: req.query.today })); } catch (e) { res.status(500).json({ error: e.message }); } });
}
module.exports = { attach, weekOf, weekView, mondayOf, kindOf };

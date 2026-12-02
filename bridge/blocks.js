// Training blocks (Harry, 2 Dec 2026: "I want to reorganize the app the way into training blocks").
// A block is a stretch of the plan with a name, a start, an end and a goal. Its sessions are read live from the
// intervals.icu calendar (planned workouts, any sport) and matched to what was done (intervals.icu activities and the
// player's own rides), then grouped by week counted from the block's first day.
//   GET /blocks           every block, worked out for today: weeks, sessions with done / today / planned / missed,
//                         progress (sessions done of planned, hard sessions done of planned) and the tests that open
//                         and close it
//   PUT /blocks           { blocks: [{ id?, name, start, end, goal }] } -> the list as kept
// The blocks themselves are kept on the site (store key 'training-blocks'). Until one is saved, the page shows the
// block that started with the Dec 1 ramp test, marked as not saved yet.
const { getJSON, setJSON } = require('./storage');
const { auth } = require('./auth');
const tz = require('./tz');

const KEY = 'training-blocks';
const MAX_DAYS = 112;          // 16 weeks: longer than that is a season, not a block
const isKey = s => /^\d{4}-\d{2}-\d{2}$/.test(String(s || ''));
const DEFAULT_BLOCKS = [{ id: 'b-2026-12-01', name: 'December VO2 build', start: '2026-12-01', end: '2026-12-20',
  goal: 'Build on the Dec 1 ramp test: one bike VO2 day and one steep treadmill walk a week, easy rides and runs around them. VO2 days aim for 8 to 12 minutes above the line.' }];

// ---------- reading a session ----------
const TEST = /\btest\b/i;
const HARD = /^(hard|vo2|threshold|race)\b|\bvo2\b|40\/20|threshold/i;
const OFF = /^no\b/i;                   // "NO RUN - travel day": a marker, not a session
function kindOf(type, name) {
  const t = String(type || ''), n = String(name || '');
  if (/weight|strength/i.test(t) || /^lift\b/i.test(n)) return 'lift';
  if (/walk|hike/i.test(t) || /\bwalk\b/i.test(n) && !/jog/i.test(n)) return 'walk';
  if (/run/i.test(t)) return 'run';
  if (/ride|cycl|bike/i.test(t)) return 'ride';
  return 'other';
}
// the activity types that can count as a session of each kind (a treadmill walk is planned as a Run and may be
// recorded as a Walk, and the other way round)
const FAMILY = { ride: /ride|cycl|bike/i, run: /run|walk|hike/i, walk: /run|walk|hike/i, lift: /weight|strength|workout/i, other: /./ };
const dateOf = e => String(e.start_date_local || '').slice(0, 10);
const timeOf = e => { const t = String(e.start_date_local || '').slice(11, 16); return /^\d{2}:\d{2}$/.test(t) && t !== '00:00' ? t : null; };

// ---------- the blocks as kept ----------
function clean(list) {
  const out = [];
  for (const b of Array.isArray(list) ? list.slice(0, 40) : []) {
    if (!b || !isKey(b.start) || !isKey(b.end) || b.end < b.start) continue;
    const span = Math.round((Date.parse(b.end) - Date.parse(b.start)) / 864e5) + 1;
    if (span > MAX_DAYS) continue;
    const name = String(b.name || '').trim().slice(0, 60) || 'Block';
    out.push({ id: String(b.id || ('b-' + b.start)).replace(/[^\w-]/g, '').slice(0, 40), name, start: b.start, end: b.end,
      goal: String(b.goal || '').trim().slice(0, 300) });
  }
  return out.sort((a, b) => a.start < b.start ? -1 : 1);
}
async function kept() {
  const v = await getJSON(KEY, null);
  if (v && Array.isArray(v.blocks)) return { blocks: clean(v.blocks), saved: true };
  return { blocks: DEFAULT_BLOCKS.slice(), saved: false };
}

// ---------- one block, worked out ----------
// events: intervals.icu planned workouts; acts: intervals.icu activities; rides: the player's own ride index
function workOut(block, events, acts, rides, today) {
  const used = new Set();
  const sessions = events
    .filter(e => dateOf(e) >= block.start && dateOf(e) <= block.end && String(e.category || 'WORKOUT').toUpperCase() === 'WORKOUT' && !OFF.test(String(e.name || '')))
    .sort((a, b) => String(a.start_date_local) < String(b.start_date_local) ? -1 : 1)
    .map(e => {
      const date = dateOf(e), name = String(e.name || 'Session').slice(0, 80), kind = kindOf(e.type, name);
      const test = TEST.test(name), hard = !test && HARD.test(name);
      // done: an activity intervals.icu paired with this plan, or the player's ride of it, or an activity that day of
      // the same family not already counted for another session
      let done = acts.find(a => String(a.paired_event_id || '') === String(e.id) && !used.has(a.id));
      if (!done) { const r = rides.find(x => String(x.workout_id || '') === 'icu-' + e.id); if (r) done = { id: 'player-' + r.id, name: r.name }; }
      if (!done) done = acts.find(a => !used.has(a.id) && dateOf(a) === date && !a.paired_event_id && FAMILY[kind].test(String(a.type || '')));
      if (done) used.add(done.id);
      const status = done ? 'done' : date < today ? 'missed' : date === today ? 'today' : 'planned';
      const mins = e.moving_time ? Math.round(e.moving_time / 60) : null;
      return { id: 'icu-' + e.id, event_id: e.id, date, time: timeOf(e), name, type: e.type || null, kind, hard, test, status,
        duration_min: mins, load: e.icu_training_load != null ? e.icu_training_load : null,
        notes: String(e.description || '').slice(0, 1200), playable: kind === 'ride',
        done_as: done ? String(done.name || '').slice(0, 80) : null };
    });
  // weeks counted from the block's first day
  const weeks = [];
  for (let k = 0, s = block.start; s <= block.end; k++, s = tz.shiftKey(s, 7)) {
    const e = tz.shiftKey(s, 6) > block.end ? block.end : tz.shiftKey(s, 6);
    weeks.push({ n: k + 1, start: s, end: e, current: today >= s && today <= e, sessions: sessions.filter(x => x.date >= s && x.date <= e) });
  }
  const real = sessions;
  const hard = real.filter(x => x.hard);
  const tests = real.filter(x => x.test);
  const firstWeekEnd = tz.shiftKey(block.start, 6), lastWeekStart = tz.shiftKey(block.end, -6);
  const opens = tests.filter(x => x.date <= firstWeekEnd);
  const closes = tests.filter(x => x.date >= lastWeekStart && !opens.includes(x));
  const phase = today < block.start ? 'next' : today > block.end ? 'past' : 'current';
  const span = Math.round((Date.parse(block.end) - Date.parse(block.start)) / 864e5) + 1;
  const dayN = phase === 'current' ? Math.round((Date.parse(today) - Date.parse(block.start)) / 864e5) + 1 : null;
  return Object.assign({}, block, { phase, days: span, day: dayN, week_now: weeks.findIndex(w => w.current) + 1 || null,
    progress: { done: real.filter(x => x.status === 'done').length, planned: real.length,
      missed: real.filter(x => x.status === 'missed').length,
      hard_done: hard.filter(x => x.status === 'done').length, hard_planned: hard.length },
    opens, closes, weeks });
}

async function blocksView(opts) {
  const o = opts || {};
  const today = o.today || tz.todayKey();
  const { blocks, saved } = await kept();
  const out = { today, saved, blocks: [], intervals: { configured: true, error: null, last_activity: null } };
  if (!blocks.length) return out;
  const I = require('./icu-workouts');
  const oldest = blocks.reduce((m, b) => b.start < m ? b.start : m, blocks[0].start);
  const newest = blocks.reduce((m, b) => b.end > m ? b.end : m, blocks[0].end);
  let events = [], acts = [];
  try {
    const ev = await I.eventsBetween(oldest, newest, o);
    events = ev.events; out.intervals.configured = ev.configured; out.intervals.fixture = !!ev.fixture;
    // activities up to today only, and back a month before the first block so "last finished activity" means something
    const ac = await I.activitiesBetween(tz.shiftKey(oldest, -30), today < newest ? today : newest, o);
    acts = ac.activities || [];
  } catch (e) { out.intervals.error = e.message; }
  const last = acts.map(dateOf).filter(isKey).sort().pop();
  out.intervals.last_activity = last || null;
  let rides = [];
  try { rides = await require('./player').ridesBetween(oldest, newest); } catch (e) { rides = []; }
  const worked = blocks.map(b => workOut(b, events, acts, rides, today));
  // the current block on top, then the next ones, then the past ones newest first
  const rank = { current: 0, next: 1, past: 2 };
  out.blocks = worked.sort((a, b) => rank[a.phase] - rank[b.phase] || (a.phase === 'past' ? (a.start < b.start ? 1 : -1) : (a.start < b.start ? -1 : 1)));
  return out;
}

function attach(app) {
  app.get('/blocks', async (req, res) => { if (!auth(req, res)) return;
    try { res.json(await blocksView({ today: isKey(req.query.today) ? req.query.today : undefined })); }
    catch (e) { res.status(500).json({ error: e.message }); } });
  app.put('/blocks', async (req, res) => { if (!auth(req, res)) return;
    const list = clean(req.body && req.body.blocks);
    if (!list.length && !(req.body && Array.isArray(req.body.blocks) && req.body.blocks.length === 0)) return res.status(400).json({ error: 'each block needs a name, a start and an end (YYYY-MM-DD), the end on or after the start, 16 weeks at most' });
    await setJSON(KEY, { blocks: list, saved_at: new Date().toISOString() });
    res.json({ ok: true, blocks: list }); });
}
module.exports = { attach, workOut, blocksView, clean, kindOf, DEFAULT_BLOCKS, KEY };

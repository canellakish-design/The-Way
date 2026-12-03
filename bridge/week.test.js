// node bridge/week.test.js — the week for the watch (week.js): Monday to Sunday of the day sent, sessions on
// their days in start order with times and minutes, the "NO ..." marker as kind off, done from a paired activity
// or a same-day activity of the same family (each counted once), tests and hard sessions flagged.
// Names here are made up; no real plan is kept in the repo.
const assert = require('assert');
const W = require('./week');
let n = 0;
const ok = (name, fn) => { fn(); n++; console.log('ok ' + name); };

const ev = (id, at, type, name, min) => ({ id, category: 'WORKOUT', start_date_local: at + ':00', type, name, moving_time: min ? min * 60 : null });
const events = [
  ev(1, '2027-01-04T19:00', 'Run', 'NO RUN - rest day', null),
  ev(2, '2027-01-05T06:00', 'VirtualRide', 'RAMP TEST - sample', 60),
  ev(3, '2027-01-05T07:20', 'WeightTraining', 'LIFT - A', 45),
  ev(5, '2027-01-06T13:15', 'Ride', 'EASY LONG - sample', 150),
  ev(4, '2027-01-06T09:00', 'Run', 'EASY RUN - sample', 25),
  ev(6, '2027-01-07T14:20', 'Run', 'RAMP TEST - treadmill walk', 45),
  ev(7, '2027-01-08T00:00', 'Ride', 'VO2 - 5x3', 60),
  ev(8, '2027-01-11T06:00', 'Ride', 'Next week', 60),               // the next Monday: not this week
  Object.assign(ev(9, '2027-01-09T08:00', 'Ride', 'A note', 0), { category: 'NOTE' })
];
const acts = [
  { id: 'a1', start_date_local: '2027-01-05T06:02:00', type: 'VirtualRide', paired_event_id: 2 },
  { id: 'a2', start_date_local: '2027-01-06T09:03:00', type: 'Run' },
  { id: 'a3', start_date_local: '2027-01-06T13:20:00', type: 'Walk' }                 // a walk is not the ride
];

ok('Monday to Sunday of the day sent', () => {
  assert.strictEqual(W.mondayOf('2027-01-07'), '2027-01-04');
  assert.strictEqual(W.mondayOf('2027-01-04'), '2027-01-04');
  assert.strictEqual(W.mondayOf('2027-01-10'), '2027-01-04');            // a Sunday belongs to the week before it
  const w = W.weekOf('2027-01-07', events, acts);
  assert.strictEqual(w.start, '2027-01-04');
  assert.deepStrictEqual(w.days.map(d => d.date), ['2027-01-04', '2027-01-05', '2027-01-06', '2027-01-07', '2027-01-08', '2027-01-09', '2027-01-10']);
  assert.strictEqual(w.days.reduce((s, d) => s + d.s.length, 0), 7);   // no next week, no note
});
ok('sessions in start order, with time and minutes', () => {
  const w = W.weekOf('2027-01-07', events, acts);
  assert.deepStrictEqual(w.days[2].s.map(s => [s.k, s.tm, s.m]), [['run', 540, 25], ['ride', 795, 150]]);
  assert.strictEqual(w.days[4].s[0].tm, null);                             // midnight: some time that day
});
ok('the NO marker is kind off, never done', () => {
  const w = W.weekOf('2027-01-07', events, acts);
  assert.deepStrictEqual(w.days[0].s.map(s => [s.k, s.d]), [['off', 0]]);
});
ok('done from a paired activity or a same-day one of the same family', () => {
  const w = W.weekOf('2027-01-07', events, acts);
  assert.deepStrictEqual(w.days[1].s.map(s => s.d), [1, 0]);           // the lift has no activity
  assert.deepStrictEqual(w.days[2].s.map(s => s.d), [1, 0]);           // the run counted once; the walk is not the ride
});
ok('kinds, tests and hard sessions', () => {
  const w = W.weekOf('2027-01-07', events, acts);
  assert.deepStrictEqual([w.days[1].s[0].k, w.days[1].s[0].x, w.days[1].s[1].k], ['ride', 1, 'lift']);
  assert.deepStrictEqual([w.days[3].s[0].k, w.days[3].s[0].x], ['walk', 1]);
  assert.deepStrictEqual([w.days[4].s[0].h, w.days[4].s[0].x], [1, 0]);
});
ok('small enough for the watch', () => {
  assert.ok(JSON.stringify(W.weekOf('2027-01-07', events, acts)).length < 2000);
});
W.weekView({ today: '2027-01-07' }).then(v => {
  // no intervals.icu key here: the week still comes back, empty, saying why
  assert.strictEqual(v.days.length, 7);
  assert.ok(v.src === 'none' || v.src === 'fixture');
  n++; console.log('ok with no key the week comes back empty, saying why');
  console.log(n + ' passed');
}).catch(e => { console.error(e); process.exit(1); });

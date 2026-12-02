// node bridge/blocks.test.js — the training blocks: sessions grouped by week, done / today / planned / missed, the
// progress line, and the tests that open and close a block. Made-up sessions, no intervals.icu call.
const assert = require('assert');
const B = require('./blocks');

const ev = (id, date, time, type, name, min) => ({ id, category: 'WORKOUT', type, name, start_date_local: `${date}T${time}:00`, moving_time: min * 60 });
const events = [
  ev(1, '2026-12-01', '06:00', 'VirtualRide', 'RAMP TEST - on the workout player', 65),
  ev(2, '2026-12-01', '07:20', 'WeightTraining', 'LIFT - Push', 45),
  ev(3, '2026-12-02', '09:00', 'Run', 'EASY RUN - 4x2/2 jog walk', 25),
  ev(4, '2026-12-03', '14:20', 'Run', 'RAMP TEST - treadmill walk, Balke', 45),
  ev(5, '2026-12-08', '06:15', 'VirtualRide', 'VO2 40/20s - calibration, 2 blocks', 74),
  ev(6, '2026-12-11', '09:30', 'Run', 'HARD - Steep treadmill walk 4x4', 56),
  ev(7, '2026-12-15', '07:00', 'VirtualRide', 'HARD - VO2 40/20s, 2 to 3 blocks', 88),
  ev(8, '2026-12-20', '07:00', 'VirtualRide', 'RAMP TEST - retest', 65),
  ev(9, '2026-11-30', '19:00', 'Run', 'NO RUN - travel day (delete this)', 0),
  ev(10, '2026-12-02', '13:15', 'Ride', 'EASY LONG - 2h30 Z1 outdoor', 150)];
const acts = [
  { id: 'i1', type: 'VirtualRide', name: 'Ramp test', start_date_local: '2026-12-01T06:02:00', paired_event_id: 1 },
  { id: 'i2', type: 'WeightTraining', name: 'Strength', start_date_local: '2026-12-01T07:25:00' }];
const block = { id: 'b1', name: 'Test block', start: '2026-12-01', end: '2026-12-20', goal: 'g' };

const v = B.workOut(block, events, acts, [], '2026-12-02');
assert.strictEqual(v.phase, 'current'); assert.strictEqual(v.day, 2); assert.strictEqual(v.days, 20);
assert.deepStrictEqual(v.weeks.map(w => [w.start, w.end]), [['2026-12-01', '2026-12-07'], ['2026-12-08', '2026-12-14'], ['2026-12-15', '2026-12-20']], 'weeks count from the block\'s first day; the last is cut at the end');
assert.strictEqual(v.week_now, 1);
const s = id => v.weeks.flatMap(w => w.sessions).find(x => x.event_id === id);
assert.strictEqual(s(9), undefined, 'a "NO RUN" marker is not a session (and lies outside the block)');
assert.strictEqual(s(1).status, 'done', 'paired by intervals.icu'); assert.ok(s(1).test && !s(1).hard);
assert.strictEqual(s(2).status, 'done', 'same day, same family, not paired elsewhere');
assert.strictEqual(s(3).status, 'today'); assert.strictEqual(s(3).kind, 'run');
assert.strictEqual(s(4).kind, 'walk'); assert.strictEqual(s(4).status, 'planned');
assert.strictEqual(s(6).kind, 'walk'); assert.ok(s(6).hard);
assert.ok(s(5).hard && s(7).hard); assert.ok(s(5).playable && !s(6).playable);
assert.deepStrictEqual(v.progress, { done: 2, planned: 9, missed: 0, hard_done: 0, hard_planned: 3 });
assert.deepStrictEqual(v.opens.map(x => x.event_id), [1, 4], 'the tests in the first week open it');
assert.deepStrictEqual(v.closes.map(x => x.event_id), [8], 'a test in the last week closes it');

const later = B.workOut(block, events, acts, [{ id: 5, workout_id: 'icu-3', name: 'Run' }], '2026-12-04');
assert.strictEqual(later.weeks[0].sessions.find(x => x.event_id === 3).status, 'done', 'the player\'s own ride of it counts');
assert.strictEqual(later.weeks[0].sessions.find(x => x.event_id === 4).status, 'missed');

const past = B.workOut(block, events, acts, [], '2027-01-05');
assert.strictEqual(past.phase, 'past'); assert.strictEqual(past.week_now, null);
assert.strictEqual(B.workOut(block, events, [], [], '2026-11-20').phase, 'next');

assert.deepStrictEqual(B.clean([{ name: 'x', start: '2026-12-05', end: '2026-12-01' }, { name: 'long', start: '2026-01-01', end: '2026-12-31' }]), [], 'end before start, or longer than 16 weeks, is refused');
assert.strictEqual(B.clean([{ name: '', start: '2026-12-01', end: '2026-12-20' }])[0].name, 'Block');
assert.strictEqual(B.kindOf('Run', 'EASY RUN - 6x2/2 jog walk'), 'run');
assert.strictEqual(B.kindOf('WeightTraining', 'LIFT - Pull'), 'lift');
console.log('ok blocks: weeks, status, progress, opens and closes');

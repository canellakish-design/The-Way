"use strict";
/* THE WAY — training blocks, the home page (#blocks). Harry, 2 Dec 2026: "I want to reorganize the app the way into
   training blocks." The plan is shown as blocks, not loose sessions: the current block on top, the next and past
   ones below. Each block has a name, its dates, a goal, the tests that open and close it, a progress line, and its
   sessions grouped by week. A ride opens in the workout player (#player?id=…) exactly as before; any other session
   opens to its notes. The bridge works it all out (GET /blocks, bridge/blocks.js); the blocks are edited at the foot
   of the page (PUT /blocks). Uses shell.js's globals: V, view, bridge, esc, hm12. */
(function(){
  const alive = () => { const h = location.hash.replace("#", "").split("?")[0]; return h !== "player"; };
  const day = k => /^\d{4}-\d{2}-\d{2}$/.test(k || "") ? new Date(k + "T12:00:00").toLocaleDateString("en-US", { weekday: "short", month: "short", day: "numeric" }) : "";
  const dow = k => new Date(k + "T12:00:00").toLocaleDateString("en-US", { weekday: "short" });
  const dnum = k => +k.slice(8, 10);
  const plural = (n, w) => `${n} ${w}${n === 1 ? "" : "s"}`;
  const MARK = { done: "✓", missed: "✕", today: "●", planned: "○" };
  const WORD = { done: "done", missed: "missed", today: "today", planned: "planned" };
  const KIND = { ride: "Ride", run: "Run", walk: "Walk", lift: "Lift", other: "Session" };
  let DATA = null, EDIT = false;

  function bar(n, of){ const p = of ? Math.round(n / of * 100) : 0; return `<span class="bk-bar" aria-hidden="true"><i style="width:${p}%"></i></span>`; }

  function sessionRow(s){
    const tags = (s.test ? `<span class="hu-chip bk-test">Test</span>` : "") + (s.hard ? `<span class="hu-chip bk-hard">Hard</span>` : "");
    const meta = [KIND[s.kind] || "Session", s.duration_min ? s.duration_min + " min" : "", s.time ? hm12(s.time) : ""].filter(Boolean).join(" · ");
    const head = `<span class="bk-st bk-${s.status}" title="${WORD[s.status]}">${MARK[s.status]}</span>
      <span class="bk-day"><b>${esc(dow(s.date))}</b> ${dnum(s.date)}</span>
      <span class="bk-main"><span class="bk-name">${esc(s.name)}</span><span class="bk-meta">${esc(meta)} · ${WORD[s.status]}${s.done_as && s.done_as !== s.name ? " as " + esc(s.done_as) : ""}</span></span>
      <span class="bk-tags">${tags}</span>`;
    if (s.playable) return `<a class="bk-row bk-ride${s.status === "today" ? " bk-now" : ""}" href="#player?id=${encodeURIComponent(s.id)}">${head}<span class="bk-go" aria-label="open in the player">›</span></a>`;
    return `<details class="bk-row-d"><summary class="bk-row${s.status === "today" ? " bk-now" : ""}">${head}<span class="bk-go">+</span></summary>
      <div class="bk-notes small">${s.notes ? esc(s.notes).replace(/\n/g, "<br>") : "No notes on this session."}</div></details>`;
  }

  function weekHTML(w, open){
    const done = w.sessions.filter(s => s.status === "done").length;
    return `<details class="bk-week"${open ? " open" : ""}><summary><span class="hu-lab">Week ${w.n}${w.current ? " · this week" : ""}</span>
      <span class="bk-wdates">${esc(day(w.start))} to ${esc(day(w.end))}</span><span class="bk-wcount">${done} of ${w.sessions.length} done</span></summary>
      ${w.sessions.length ? `<div class="bk-list">${w.sessions.map(sessionRow).join("")}</div>` : `<div class="small bk-empty">Nothing planned this week.</div>`}</details>`;
  }

  function testLine(label, xs, none){
    return `<div class="bk-tl"><span class="hu-lab">${label}</span><span>${xs.length ? xs.map(x => `${esc(x.name)} · ${esc(day(x.date))} · ${WORD[x.status]}`).join("<br>") : `<span class="small">${none}</span>`}</span></div>`;
  }

  function blockHTML(b){
    const p = b.progress, cur = b.phase === "current";
    const where = cur ? `Current block · week ${b.week_now} of ${b.weeks.length} · day ${b.day} of ${b.days}` : b.phase === "next" ? `Next block · starts ${day(b.start)}` : "Past block";
    const body = `
      <div class="bk-dates">${esc(day(b.start))} to ${esc(day(b.end))} · ${plural(b.weeks.length, "week")}</div>
      ${b.goal ? `<div class="bk-goal">${esc(b.goal)}</div>` : ""}
      <div class="bk-prog">
        <div class="bk-pl"><span class="hu-lab">Sessions</span><span class="bk-pn">${p.done} of ${p.planned} done</span>${bar(p.done, p.planned)}</div>
        <div class="bk-pl"><span class="hu-lab">Hard sessions</span><span class="bk-pn">${p.hard_done} of ${p.hard_planned} done</span>${bar(p.hard_done, p.hard_planned)}</div>
        ${p.missed ? `<div class="small bk-missed">${plural(p.missed, "session")} missed</div>` : ""}
      </div>
      ${testLine("Opens with", b.opens, "No test in the first week.")}
      ${testLine("Closes with", b.closes, "No retest planned yet.")}
      <div class="bk-weeks">${b.weeks.map(w => weekHTML(w, cur ? w.current : false)).join("")}</div>`;
    if (cur) return `<section class="card day bk-block bk-cur"><div class="hu-lab bk-where">${esc(where)}</div><h2 class="bk-h">${esc(b.name)}</h2>${body}</section>`;
    return `<details class="card bk-block bk-${b.phase}"><summary><div class="hu-lab bk-where">${esc(where)}</div><h2 class="bk-h">${esc(b.name)}</h2>
      <div class="small">${esc(day(b.start))} to ${esc(day(b.end))} · ${p.done} of ${p.planned} done · hard ${p.hard_done} of ${p.hard_planned}</div></summary>${body}</details>`;
  }

  function notices(d){
    const out = [], I = d.intervals || {};
    if (I.configured === false) out.push("intervals.icu is not connected on this site, so no sessions show.");
    if (I.error) out.push("intervals.icu did not answer: " + esc(String(I.error).slice(0, 160)));
    if (I.fixture) out.push("Local test data (THE_WAY_PLAN_FIXTURE), not the live plan.");
    if (I.configured !== false && !I.error && I.last_activity && I.last_activity < shift(d.today, -3)) out.push(`The last finished activity on intervals.icu is ${esc(day(I.last_activity))}, so later sessions may show as missed when they were done.`);
    if (!d.saved) out.push("This block was set from the plan and is not saved yet. Edit blocks below to change or save it.");
    return out.map(t => `<div class="small bk-note">${t}</div>`).join("");
  }
  function shift(k, n){ const t = new Date(k + "T12:00:00Z"); t.setUTCDate(t.getUTCDate() + n); return t.toISOString().slice(0, 10); }

  function editHTML(d){
    const raw = (d.blocks || []).slice().sort((a, b) => a.start < b.start ? -1 : 1);
    const row = (b, i) => `<fieldset class="bk-f" data-i="${i}"><input class="bk-in" name="name" maxlength="60" placeholder="Name" value="${esc(b.name || "")}">
      <div class="bk-dd"><label>Start <input type="date" name="start" value="${esc(b.start || "")}"></label><label>End <input type="date" name="end" value="${esc(b.end || "")}"></label></div>
      <textarea class="bk-in" name="goal" maxlength="300" rows="2" placeholder="Goal">${esc(b.goal || "")}</textarea>
      <input type="hidden" name="id" value="${esc(b.id || "")}"><button type="button" class="bk-rm" data-rm="${i}">Remove</button></fieldset>`;
    return `<section class="card bk-edit"><h4>Edit blocks</h4><form id="bkForm">${raw.map(row).join("")}</form>
      <div class="bk-ctl"><button type="button" id="bkAdd">Add a block</button><button type="button" class="primary" id="bkSave">Save</button><button type="button" id="bkCancel">Cancel</button></div>
      <div class="small" id="bkMsg">Sessions come from the intervals.icu plan; a block only sets the dates they are grouped in. 16 weeks at most.</div></section>`;
  }
  function readForm(){
    return Array.from(document.querySelectorAll("#bkForm .bk-f")).map(f => {
      const g = n => (f.querySelector(`[name="${n}"]`) || {}).value || "";
      return { id: g("id") || undefined, name: g("name"), start: g("start"), end: g("end"), goal: g("goal") };
    });
  }
  function bindEdit(){
    const add = document.getElementById("bkAdd"), save = document.getElementById("bkSave"), cancel = document.getElementById("bkCancel");
    if (add) add.onclick = () => { const list = readForm(); const last = list[list.length - 1]; const s = last && last.end ? shift(last.end, 1) : DATA.today;
      DATA.blocks = list.concat([{ name: "", start: s, end: shift(s, 20), goal: "" }]); paint(); };
    document.querySelectorAll("[data-rm]").forEach(b => b.onclick = () => { const list = readForm(); list.splice(+b.dataset.rm, 1); DATA.blocks = list; paint(); });
    if (cancel) cancel.onclick = () => { EDIT = false; V.blocks(); };
    if (save) save.onclick = async () => {
      const msg = document.getElementById("bkMsg"); save.disabled = true;
      try { await bridge("/blocks", { method: "PUT", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ blocks: readForm() }) }); EDIT = false; V.blocks(); }
      catch (e) { save.disabled = false; if (msg) msg.textContent = "Not saved: " + String(e.message || "").replace(/^bridge \d+ — /, ""); }
    };
  }

  function paint(){
    const d = DATA;
    const top = `<div class="bk-top"><h2 class="pl-h">Training blocks</h2><span class="hu-chip hu-dim">${esc(day(d.today))}</span></div>`;
    if (EDIT){ view.innerHTML = top + editHTML(d); bindEdit(); return; }
    const blocks = d.blocks || [];
    // the current block first; what to know about the data under it, so the block is the first thing on a phone
    const html = blocks.map(blockHTML);
    view.innerHTML = top
      + (html.length ? html[0] + notices(d) + html.slice(1).join("") : notices(d) + `<div class="card"><div class="small">No blocks yet.</div></div>`)
      + `<div class="bk-ctl bk-foot"><button type="button" id="bkEdit">Edit blocks</button><a class="btn" href="#player">Today in the player</a></div>`;
    const ed = document.getElementById("bkEdit");
    if (ed) ed.onclick = () => { EDIT = true; paint(); };
  }

  V.blocks = async function(){
    view.innerHTML = `<div class="bk-top"><h2 class="pl-h">Training blocks</h2></div><div class="small">loading the plan…</div>`;
    let d = null, err = null;
    const q = new URLSearchParams(location.hash.split("?")[1] || "");
    try { d = await bridge("/blocks" + (q.get("today") ? "?today=" + encodeURIComponent(q.get("today")) : "")); } catch (e) { err = e; }
    if (!alive()) return;
    if (!d){ view.innerHTML = `<div class="bk-top"><h2 class="pl-h">Training blocks</h2></div><div class="small">Couldn't load the blocks: ${esc(String(err && err.message || "").replace(/^bridge \d+ — /, "").slice(0, 200))}. <a href="#player">Open today's session in the player</a>.</div>`; return; }
    DATA = d; EDIT = false; paint();
  };
})();

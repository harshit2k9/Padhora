/* Padhora web — views. */

const Views = { mount: {} };

function pageHead(title, subtitle, action = '') {
  return `<header class="page-head">
    <div class="page-head-copy">
      <span class="page-eyebrow"><i></i> PADHORA <b>/</b> STUDENT SPACE</span>
      <h1>${esc(title)}</h1>
      <p>${esc(subtitle)}</p>
    </div>
    <div class="row page-head-actions">${action}</div>
  </header>`;
}

function slotHtml(entry, key, options = {}) {
  const color = subjectColor(entry.subject);
  const done = isDoneOn(entry, key);
  const canEdit = options.edit && (entry.owner_id === S.me.id || (entry.is_shared && isAdminOf(entry.section_id)));
  const canDelete = entry.owner_id === S.me.id || (entry.is_shared && isAdminOf(entry.section_id));
  return `<div class="slot" style="${done ? 'border-color:rgba(34,193,166,.45)' : ''}">
    <i class="bar" style="background:${color}"></i>
    <div class="grow">
      <div class="when">${fmtRange(asInt(entry.start_min), asInt(entry.end_min))}${entry.room ? ' · ' + esc(entry.room) : ''}</div>
      <div class="title">${esc(entry.subject)}</div>
      <div class="sub">${entry.topic ? esc(entry.topic) + ' · ' : ''}${entry.kind === 'study' ? 'Study block' : 'Class'}${entry.is_shared ? ' · section' : ''}</div>
      <div class="row" style="gap:6px;margin-top:8px;flex-wrap:wrap">
        ${options.attendance
          ? `<button class="btn small-btn soft" data-attend="${esc(entry.subject)}" data-key="${key}" data-hours="${entryHours(entry)}">Present · ${fmtHrs(entryHours(entry))}</button>
             <button class="btn small-btn ghost" data-absent="${esc(entry.subject)}" data-key="${key}" data-hours="${entryHours(entry)}">Absent · ${fmtHrs(entryHours(entry))}</button>`
          : `<button class="btn small-btn ${done ? 'done-pill' : 'soft'}" data-complete="${esc(entry.id)}" data-key="${key}">${done ? '✓ Done' : 'Mark done'}</button>`}
        ${canEdit ? `<button class="btn small-btn ghost" data-edit-entry="${esc(entry.id)}" data-key="${key}">Edit</button>` : ''}
        ${!options.attendance ? `<button class="btn small-btn ghost" data-focus-entry="${esc(entry.id)}">Focus</button>` : ''}
        ${canDelete ? `<button class="btn small-btn ghost" data-del-entry="${esc(entry.id)}" data-key="${key}" title="Delete slot">🗑</button>` : ''}
      </div>
    </div>
  </div>`;
}

/* ---------------------------------------------------------------- today */
Views.today = () => {
  const now = new Date();
  const key = dayKey(now);
  const today = entriesForDay(now);
  const next = nextSlot();
  const doneCount = today.filter((e) => isDoneToday(e, key)).length;
  const summary = myAttendanceSummary();
  const overall = summary.length
    ? Math.round(summary.reduce((a, s) => a + s.present, 0) / summary.reduce((a, s) => a + s.total, 0) * 100) : 0;
  const finished = today.filter((e) => e.kind === 'class' && asInt(e.end_min) <= now.getHours() * 60 + now.getMinutes());
  const pending = finished.filter((e) => !S.attendance.some((a) => String(a.on_date).slice(0, 10) === key && a.subject === e.subject));
  const lowAttendance = summary.filter((s) => s.percent < 75);
  const dueSoon = S.assignments.filter((a) => !a.submitted)
    .sort((a, b) => new Date(a.due_at) - new Date(b.due_at)).slice(0, 2);
  const nextExam = S.exams.filter((e) => parseDay(e.exam_date) >= parseDay(key)).sort((a, b) => String(a.exam_date).localeCompare(String(b.exam_date)))[0];

  return `${pageHead(`Hi, ${esc((S.me.name || '').split(' ')[0])}`, now.toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' }),
    `<button class="btn small-btn" data-add-entry>+ Add slot</button>`)}
    ${groupFilterBar()}
    <div class="hero-card">
      <div class="glow"></div>
      <div class="between" style="position:relative">
        <div>
          <div class="tiny muted" style="letter-spacing:1px;text-transform:uppercase">Next up</div>
          ${next ? `<div style="font-size:22px;font-weight:800;margin-top:5px;letter-spacing:-.6px">${esc(next.entry.subject)}</div>
            <div class="small muted">${esc(next.entry.kind === 'study' ? 'Study block' : 'Class')} · ${fmtRange(asInt(next.entry.start_min), asInt(next.entry.end_min))} · ${esc(prettyDay(parseDay(next.key)))}</div>`
            : `<div style="font-size:20px;font-weight:800;margin-top:5px">No upcoming slot</div><div class="small muted">Add a class or study block to your week.</div>`}
        </div>
        ${next ? `<button class="icon-btn" data-complete="${esc(next.entry.id)}" data-key="${next.key}" title="Mark done">${isDoneToday(next.entry, next.key) ? '✓' : '○'}</button>` : ''}
      </div>
    </div>

    <div class="stat-grid">
      <div class="stat"><b>${asInt(S.me.points)}</b><span>Points</span></div>
      <div class="stat"><b>${doneCount}/${today.length}</b><span>Today done</span></div>
      <div class="stat"><b>${streakDays()}</b><span>Day streak</span></div>
      <div class="stat"><b>${overall}%</b><span>Attendance</span></div>
    </div>

    ${pending.length ? `<div class="section-title">Confirm attendance</div>
      ${pending.map((e) => slotHtml(e, key, { attendance: true })).join('')}` : ''}

    ${lowAttendance.length ? `<div class="card" style="margin-top:12px;border-color:rgba(255,138,76,.32);background:rgba(255,138,76,.07)">
      <b class="small">⚠ Attendance below 75%</b>
      <div class="small muted" style="margin-top:3px">${esc(lowAttendance.map((s) => `${s.subject} ${s.percent}%`).join(' · '))}</div>
    </div>` : ''}

    <div class="section-title">Today · ${WEEK_FULL[weekdayIndex(now)]}</div>
    ${today.length ? today.map((e) => slotHtml(e, key)).join('') : `<div class="empty"><div class="big">☀</div><b>Nothing planned today</b>Add a class or study block, or check your week in Schedule.</div>`}

    ${dueSoon.length ? `<div class="section-title">Due soon</div>
      ${dueSoon.map((a) => `<div class="card tight between" style="margin-bottom:8px">
        <div class="grow"><div class="small" style="font-weight:700">${esc(a.title)}</div>
        <div class="tiny muted">${esc(a.subject)} · due ${esc(prettyDate(a.due_at))}</div></div>
        <button class="btn small-btn soft" data-submit="${a.id}">Submit</button>
      </div>`).join('')}` : ''}
    ${nextExam ? `<div class="section-title">Next exam</div>
      <div class="card tight between">
        <div class="grow"><div class="small" style="font-weight:700">${esc(nextExam.subject)}${nextExam.title ? ' · ' + esc(nextExam.title) : ''}</div>
        <div class="tiny muted">${esc(prettyDate(nextExam.exam_date))} · ${esc(String(nextExam.start_time || '').slice(0, 5))}${nextExam.room ? ' · ' + esc(nextExam.room) : ''}</div></div>
        <span class="pill" style="background:rgba(255,138,76,.15);color:var(--orange)">${Math.max(0, Math.round((parseDay(nextExam.exam_date) - parseDay(key)) / 86400000))}d</span>
      </div>` : ''}`;
};
Views.mount.today = () => {
  $$('[data-add-entry]').forEach((b) => b.onclick = () => openEntryModal());
  wireGroupFilter();
  wireSlotActions();
  $$('[data-attend]').forEach((b) => b.onclick = () => markAttendance(b.dataset.attend, b.dataset.key, 'present', Number(b.dataset.hours)));
  $$('[data-absent]').forEach((b) => b.onclick = () => markAttendance(b.dataset.absent, b.dataset.key, 'absent', Number(b.dataset.hours)));
  $$('[data-submit]').forEach((b) => b.onclick = () => {
    const a = S.assignments.find((x) => x.id === b.dataset.submit);
    if (a) submitAssignment(a);
  });
};

function wireSlotActions() {
  $$('[data-complete]').forEach((b) => b.onclick = () => toggleComplete(b.dataset.complete, b.dataset.key));
  $$('[data-edit-entry]').forEach((b) => b.onclick = () => {
    const entry = S.entries.find((e) => e.id === b.dataset.editEntry);
    if (entry) openEntryModal(entry, b.dataset.key || null);
  });
  $$('[data-focus-entry]').forEach((b) => b.onclick = () => {
    S.focusEntryId = b.dataset.focusEntry;
    S.view = 'focus';
    render();
  });
  $$('[data-del-entry]').forEach((b) => b.onclick = () => {
    const entry = S.entries.find((e) => e.id === b.dataset.delEntry);
    if (entry) askDeleteEntry(entry, b.dataset.key || selectedDateKey());
  });
}

/* ------------------------------------------------------------- schedule */
function weekNavHtml() {
  const monday = mondayForWeek();
  const sunday = new Date(monday); sunday.setDate(sunday.getDate() + 6);
  const offset = asInt(S.weekOffset);
  const title = offset === 0 ? 'This week' : `${fmtDay(monday)} – ${fmtDay(sunday)}`;
  const sub = offset === 0 ? `${fmtDay(monday)} – ${fmtDay(sunday)}`
    : offset === -1 ? 'Previous week' : offset === 1 ? 'Next week'
      : offset < 0 ? `${-offset} weeks ago` : `In ${offset} weeks`;
  return `<div class="week-nav">
    <button class="icon-btn" data-week-prev title="Previous week">‹</button>
    <div class="grow" style="text-align:center">
      <b style="font-size:13.5px">${esc(title)}</b>
      <div class="tiny muted">${esc(sub)}</div>
    </div>
    ${offset !== 0 ? `<button class="chip active" data-week-today>Today</button>` : ''}
    <button class="icon-btn" data-week-next title="Next week">›</button>
  </div>`;
}

function weekStripHtml() {
  const monday = mondayForWeek();
  const selected = selectedWeekDay();
  const isThisWeek = asInt(S.weekOffset) === 0;
  const todayWeekday = weekdayIndex(new Date()) + 1;
  return `<div class="week-strip">${WEEK.map((label, i) => {
    const day = i + 1;
    const d = new Date(monday); d.setDate(d.getDate() + i);
    const key = dayKey(d);
    const list = entriesForDay(d);
    const doneCount = list.filter((e) => isDoneOn(e, key)).length;
    const dot = !list.length ? 'transparent' : doneCount === list.length ? 'var(--mint)' : 'var(--muted)';
    const active = selected === day;
    const isToday = isThisWeek && todayWeekday === day;
    return `<button class="week-day ${active ? 'active' : ''} ${isToday ? 'today' : ''}" data-sched-day="${day}">
      <span class="wd">${label}</span>
      <b>${d.getDate()}</b>
      <i class="dot" style="background:${dot}"></i>
    </button>`;
  }).join('')}</div>`;
}

function weekOverviewHtml() {
  const monday = mondayForWeek();
  const selected = selectedWeekDay();
  const isThisWeek = asInt(S.weekOffset) === 0;
  const todayWeekday = weekdayIndex(new Date()) + 1;
  const sunday = new Date(monday); sunday.setDate(sunday.getDate() + 6);
  const rows = WEEK.map((label, i) => {
    const day = i + 1;
    const d = new Date(monday); d.setDate(d.getDate() + i);
    const key = dayKey(d);
    const list = entriesForDay(d);
    const isSelected = day === selected;
    const isToday = isThisWeek && todayWeekday === day;
    const color = isSelected || isToday ? 'var(--primary)' : 'var(--muted)';
    return `<button class="ov-row ${isSelected ? 'active' : ''}" data-ov-day="${day}">
      <span class="ov-day" style="color:${color}">
        <span><b>${label}</b>${isToday && !isSelected ? '<i class="today-dot"></i>' : ''}</span>
        <span class="tiny">${d.getDate()}</span>
      </span>
      <span class="wrap grow" style="gap:5px">
        ${list.length ? list.map((e) => {
          const done = isDoneOn(e, key);
          const c = subjectColor(e.subject);
          return `<span class="ov-slot ${done ? 'done' : ''}" style="background:${hexA(c, done ? 0.10 : (e.kind === 'study' ? 0.12 : 0.22))};color:${c};${done ? `border-color:${hexA(c, 0.45)}` : ''}">
            ${done ? '✓ ' : ''}<span style="${done ? 'text-decoration:line-through' : ''}">${fmtMin(asInt(e.start_min)).replace(':00', '')} ${esc(e.subject)}</span></span>`;
        }).join('') : '<span class="tiny muted" style="opacity:.6">Free</span>'}
      </span>
    </button>`;
  }).join('');
  return `<div class="card" style="padding:14px 12px">
    <div class="tiny muted" style="margin-bottom:8px">${esc(fmtDay(monday))} – ${esc(fmtDay(sunday))}</div>
    ${rows}
  </div>`;
}

Views.schedule = () => {
  const now = new Date();
  const today = parseDay(dayKey(now));
  const selectedDay = selectedWeekDay();
  const key = selectedDateKey();
  const date = parseDay(key);
  const isFuture = date > today;
  const dayEntries = entriesForDay(date);
  const shared = dayEntries.filter((e) => e.is_shared).length;
  const personal = dayEntries.length - shared;
  const heading = `${WEEK_FULL[selectedDay - 1]} ${fmtDay(date)} · ${dayEntries.length} slot${dayEntries.length === 1 ? '' : 's'}`;
  return `${pageHead('Schedule', 'Your week. Section classes show for everyone.', `<button class="btn small-btn ghost" data-export-ics>Export .ics</button><button class="btn small-btn" data-add-entry>+ Add slot</button>`)}
    ${groupFilterBar()}
    ${weekNavHtml()}
    ${weekStripHtml()}
    <div class="between" style="margin-top:18px;margin-bottom:10px;gap:8px;flex-wrap:wrap">
      <b style="font-size:15px">${esc(heading)}</b>
      <span class="wrap" style="gap:6px">
        ${personal > 0 ? `<span class="pill" style="background:rgba(34,193,166,.14);color:var(--mint)">${personal} mine</span>` : ''}
        ${shared > 0 ? `<span class="pill" style="background:rgba(76,154,255,.14);color:var(--blue)">${shared} section</span>` : ''}
      </span>
    </div>
    ${dayEntries.length
      ? dayEntries.map((e) => slotHtml(e, key, { edit: true })).join('')
      : `<div class="empty"><div class="big">▦</div><b>Nothing planned for ${WEEK_FULL[selectedDay - 1]}${isFuture ? ' (upcoming)' : ''}</b>Add a class or a study block. The reminder is set for you.</div>`}
    <div class="section-title">Week at a glance</div>
    ${weekOverviewHtml()}`;
};
Views.mount.schedule = () => {
  $$('[data-add-entry]').forEach((b) => b.onclick = () => openEntryModal());
  $$('[data-export-ics]').forEach((b) => b.onclick = exportCalendar);
  $$('[data-week-prev]').forEach((b) => b.onclick = () => { S.weekOffset = asInt(S.weekOffset) - 1; render(); });
  $$('[data-week-next]').forEach((b) => b.onclick = () => { S.weekOffset = asInt(S.weekOffset) + 1; render(); });
  $$('[data-week-today]').forEach((b) => b.onclick = () => {
    S.weekOffset = 0;
    S.schedDay = weekdayIndex(new Date()) + 1;
    render();
  });
  $$('[data-sched-day]').forEach((b) => b.onclick = () => { S.schedDay = asInt(b.dataset.schedDay); render(); });
  $$('[data-ov-day]').forEach((b) => b.onclick = () => { S.schedDay = asInt(b.dataset.ovDay); render(); });
  wireGroupFilter();
  wireSlotActions();
};

/* --------------------------------------------------------------- focus */
Views.focus = () => {
  const f = S.focus;
  const entry = S.focusEntryId ? S.entries.find((e) => e.id === S.focusEntryId) : null;
  const todayKey = dayKey(new Date());
  const sessionsToday = S.focusSessions.filter((s) => String(s.on_date || '').slice(0, 10) === todayKey);
  const minsToday = sessionsToday.reduce((a, s) => a + asInt(s.minutes), 0);
  const total = (f.onBreak ? f.breakMin : f.focusMin) * 60;
  const pct = total > 0 ? Math.max(0, Math.min(100, ((total - f.secondsLeft) / total) * 100)) : 0;
  const phase = f.onBreak ? 'Break' : f.running ? 'Focusing' : 'Ready';
  return `${pageHead('Focus timer', 'Pomodoro focus blocks with automatic breaks')}
    <div class="stat-grid" style="margin-top:0">
      <div class="stat"><b>${sessionsToday.length}</b><span>sessions today</span></div>
      <div class="stat"><b>${minsToday} min</b><span>focused today</span></div>
      <div class="stat"><b>${Math.floor(f.focusedSec / 60)} min</b><span>this session</span></div>
      <div class="stat"><b>${f.focusMin} / ${f.breakMin}</b><span>focus / break</span></div>
    </div>
    <div class="section-title">Presets</div>
    <div class="wrap" style="margin-bottom:12px">
      <button class="chip ${f.focusMin === 25 && f.breakMin === 5 ? 'active' : ''}" data-focus-preset="25,5">25 / 5</button>
      <button class="chip ${f.focusMin === 50 && f.breakMin === 10 ? 'active' : ''}" data-focus-preset="50,10">50 / 10</button>
    </div>
    <div class="card" style="margin-bottom:12px">
      <div class="between"><b class="small">Custom minutes</b><span class="tiny muted">Focus / break</span></div>
      <div class="row" style="margin-top:10px">
        <input id="focus-custom-focus" type="number" min="1" max="180" value="${f.focusMin}" style="width:90px" aria-label="Focus minutes">
        <input id="focus-custom-break" type="number" min="0" max="60" value="${f.breakMin}" style="width:90px" aria-label="Break minutes">
        <button class="btn small-btn" data-focus-custom>Set</button>
      </div>
    </div>
    <div class="card focus-clock-card">
      ${entry ? `<div class="tiny muted" style="margin-bottom:6px">For: ${esc(entry.subject)}${entry.topic ? ' · ' + esc(entry.topic) : ''}</div>` : ''}
      <div class="tiny" id="focus-phase" style="color:var(--primary);font-weight:700;letter-spacing:1px;text-transform:uppercase">${phase}</div>
      <div id="focus-clock" class="focus-clock">${fmtClock(f.secondsLeft)}</div>
      <div class="progress"><i id="focus-bar" style="width:${pct}%;background:var(--grad)"></i></div>
      <div class="between" style="margin-top:8px;gap:10px;flex-wrap:wrap">
        <span class="small muted" id="focus-mins">${Math.floor(f.focusedSec / 60)} min focused</span>
        <span class="tiny muted">+2 points per 5 minutes · max 4 rewarded hours a day</span>
      </div>
      <div class="row" style="margin-top:16px;flex-wrap:wrap">
        <button class="btn" style="flex:1" data-focus-start>${f.running ? 'Pause' : 'Start'}</button>
        <button class="btn ghost" data-focus-reset>Reset</button>
        <button class="btn soft" data-focus-save>Save session</button>
      </div>
      <div class="row" style="margin-top:10px;flex-wrap:wrap">
        <button class="btn ghost small-btn" style="flex:1" data-focus-pip>${f.pipWin ? 'Floating timer open' : 'Float timer (picture-in-picture)'}</button>
      </div>
      <div class="tiny muted" style="margin-top:8px">The floating timer stays on top of other windows while you study. Needs Chrome or Edge on desktop.</div>
      ${entry ? `<button class="btn ghost small-btn" style="margin-top:10px" data-focus-clear>Clear slot link</button>` : ''}
    </div>
    <div class="section-title">Focus music</div>
    <div class="card">
      <div class="between">
        <div class="grow"><b class="small">${f.musicOn ? 'Music on' : 'Music off'}</b>
          <div class="small muted">Plays a looping track while the focus timer runs.</div></div>
        <button class="btn small-btn ${f.musicOn ? 'soft' : 'ghost'}" data-music-toggle>${f.musicOn ? 'On' : 'Turn on'}</button>
      </div>
      ${f.musicOn ? `<div class="wrap" style="margin-top:12px">
        ${Object.entries(FOCUS_TRACKS).map(([id, label]) => `<button class="chip ${f.musicTrack === id ? 'active' : ''}" data-music-track="${id}">${esc(label)}</button>`).join('')}
      </div>
      <div class="row" style="margin-top:12px;gap:10px">
        <span class="small muted" style="white-space:nowrap">Volume</span>
        <input id="music-volume" type="range" min="0" max="1" step="0.05" value="${f.musicVolume}" style="flex:1;padding:0">
        <span class="small muted" style="width:38px;text-align:right">${Math.round(f.musicVolume * 100)}%</span>
      </div>` : ''}
    </div>
    <div class="section-title">Recent sessions</div>
    ${S.focusSessions.slice(0, 8).map((s) => `<div class="list-item">
      <div class="ico-box" style="background:var(--primary-soft);color:#cfc4ff">◷</div>
      <div class="grow"><div class="title">${esc(s.subject || 'Focus session')}</div><div class="sub">${esc(prettyDate(s.created_at))} · ${asInt(s.minutes)} min</div></div>
    </div>`).join('') || '<div class="small muted">No focus sessions yet.</div>'}`;
};
Views.mount.focus = () => {
  $$('[data-focus-preset]').forEach((b) => b.onclick = () => {
    const [fm, bm] = b.dataset.focusPreset.split(',').map(Number);
    focusSet(fm, bm);
  });
  $$('[data-focus-custom]').forEach((b) => b.onclick = () => {
    const fm = asInt(($('#focus-custom-focus') || {}).value) || 25;
    const bmInput = $('#focus-custom-break');
    const bm = bmInput ? Math.max(0, asInt(bmInput.value) || 0) : 5;
    focusSet(fm, bm);
  });
  $$('[data-focus-start]').forEach((b) => b.onclick = () => {
    if (S.focus.running) { focusPause(); b.textContent = 'Start'; }
    else { focusStart(); focusPipOpen(); }
  });
  $$('[data-focus-pip]').forEach((b) => b.onclick = () => { focusPipOpen(); });
  $$('[data-focus-reset]').forEach((b) => b.onclick = focusReset);
  $$('[data-focus-save]').forEach((b) => b.onclick = () => saveFocusSession());
  $$('[data-focus-clear]').forEach((b) => b.onclick = () => { S.focusEntryId = null; render(); });
  $$('[data-music-toggle]').forEach((b) => b.onclick = () => {
    S.focus.musicOn = !S.focus.musicOn;
    saveFocusPrefs();
    focusMusicSync();
    render();
  });
  $$('[data-music-track]').forEach((b) => b.onclick = () => {
    S.focus.musicTrack = b.dataset.musicTrack;
    saveFocusPrefs();
    focusMusicSync();
    render();
  });
  const vol = $('#music-volume');
  if (vol) vol.oninput = () => {
    S.focus.musicVolume = Math.max(0, Math.min(1, Number(vol.value) || 0));
    const pct = vol.parentElement && vol.parentElement.querySelector('span:last-child');
    if (pct) pct.textContent = `${Math.round(S.focus.musicVolume * 100)}%`;
    saveFocusPrefs();
    focusMusicSync();
  };
  focusPaint();
};

/* -------------------------------------------------------------- search */
function personName(id) {
  const p = S.people.find((x) => x.id === id) || {};
  return p.name || 'Student';
}
function searchResultsHtml() {
  const q = String(S.searchQuery || '').trim().toLowerCase();
  if (!q) {
    return `<div class="empty"><div class="big">⌕</div><b>Search everything</b>Find timetable slots, exams, assignments, chat messages, resources and doubts.</div>`;
  }
  const hit = (v) => String(v == null ? '' : v).toLowerCase().includes(q);
  const groups = [
    ['Timetable', visibleEntries().filter((e) => hit(e.subject) || hit(e.topic) || hit(e.room)).map((e) => ({
      title: e.subject + (e.topic ? ` · ${e.topic}` : ''),
      sub: `${entrySummary(e)} · ${fmtRange(asInt(e.start_min), asInt(e.end_min))}`,
      view: 'schedule',
    }))],
    ['Exams', S.exams.filter((e) => hit(e.subject) || hit(e.title) || hit(e.room)).map((e) => ({
      title: e.subject + (e.title ? ` · ${e.title}` : ''),
      sub: `${prettyDate(e.exam_date)} · ${String(e.start_time || '').slice(0, 5)}`,
      view: 'exams',
    }))],
    ['Assignments', S.assignments.filter((a) => hit(a.subject) || hit(a.title) || hit(a.details)).map((a) => ({
      title: `${a.subject} · ${a.title}`,
      sub: `Due ${prettyDate(a.due_at)}`,
      view: 'assignments',
    }))],
    ['Chat', S.messages.filter((m) => hit(m.body)).slice(-20).map((m) => ({
      title: m.body || m.file_name || 'File',
      sub: `${personName(m.user_id)} · chat`,
      view: 'section',
    }))],
    ['Resources', S.resources.filter((r) => hit(r.subject) || hit(r.title) || hit(r.file_name)).map((r) => ({
      title: r.title || r.file_name,
      sub: `${r.subject} · ${r.category}`,
      view: 'resources',
    }))],
    ['Doubts', S.doubts.filter((d) => hit(d.subject) || hit(d.title) || hit(d.body)).map((d) => ({
      title: d.title,
      sub: `${d.subject} · ${personName(d.user_id)}`,
      view: 'doubts',
    }))],
  ];
  const total = groups.reduce((a, [, list]) => a + list.length, 0);
  if (!total) return `<div class="empty"><div class="big">⌕</div><b>No matches for “${esc(S.searchQuery.trim())}”</b>Try a subject, topic, room or file name.</div>`;
  return groups.filter(([, list]) => list.length).map(([label, list]) => `<div class="section-title">${label} · ${list.length}</div>
    ${list.map((r) => `<button class="list-item pick-row" data-search-goto="${r.view}">
      <span class="grow"><span class="title ellipsis" style="display:block">${esc(r.title)}</span><span class="sub">${esc(r.sub)}</span></span>
      <span class="muted">›</span>
    </button>`).join('')}`).join('');
}
function wireSearchResults() {
  $$('[data-search-goto]').forEach((b) => b.onclick = () => { S.view = b.dataset.searchGoto; render(); });
}
Views.search = () => `${pageHead('Search everything', 'Timetable, exams, assignments, chat, resources and doubts')}
  <div class="card" style="margin-bottom:12px">
    <input id="search-box" placeholder="Search everything…" value="${esc(S.searchQuery)}" autocomplete="off">
  </div>
  <div id="search-results">${searchResultsHtml()}</div>`;
Views.mount.search = () => {
  const box = $('#search-box');
  if (!box) return;
  box.focus();
  box.oninput = () => {
    S.searchQuery = box.value;
    const host = $('#search-results');
    if (host) host.innerHTML = searchResultsHtml();
    wireSearchResults();
  };
  wireSearchResults();
};

/* ----------------------------------------------------------------- chat */
Views.section = () => {
  if (!S.active) {
    return `${pageHead('Section chat', 'Your class community, in one place')}
      <div class="chat-empty-state">
        <div class="chat-empty-icon">✦</div>
        <div class="chat-empty-copy"><span class="eyebrow">PADHORA COMMUNITY</span><h2>Your people are one group away.</h2><p>Join a section to share doubts, notes, PYQs and important updates with classmates.</p><button class="btn" data-view="groups">Explore groups <span aria-hidden="true">→</span></button></div>
      </div>`;
  }
  const members = S.active.member_count || groupMembers().length;
  const groups = S.groups.map((g) => `
    <button class="chat-group-item ${g.id === S.chatId ? 'active' : ''}" data-chat="${g.id}">
      <span class="chat-group-avatar">${esc(String(g.name || 'G').trim().slice(0,1).toUpperCase())}</span>
      <span class="chat-group-meta"><b>${esc(g.name)}</b><small>${g.id === S.chatId ? 'Currently open' : 'Open conversation'}</small></span>
      <span class="chat-group-arrow">›</span>
    </button>`).join('');
  const initial = String(S.active.name || 'S').trim().slice(0,1).toUpperCase();
  return `${pageHead('Section chat', 'Stay connected with your classmates')}
    <section class="chat-workspace">
      <aside class="chat-rail">
        <div class="chat-rail-head"><span class="eyebrow">YOUR COMMUNITY</span><span class="chat-count">${S.groups.length} ${S.groups.length === 1 ? 'group' : 'groups'}</span></div>
        <div class="chat-group-list">${groups}</div>
        <button class="chat-discover" data-view="groups"><span>＋</span> Discover groups</button>
        <div class="chat-rail-note"><span class="chat-note-icon">✧</span><div><b>Study better together</b><small>Share resources and help each other move forward.</small></div></div>
      </aside>
      <section class="chat-main">
        <header class="chat-room-head">
          <div class="chat-room-identity">
            <span class="chat-room-avatar">${esc(initial)}</span>
            <div><h2>${esc(S.active.name)}</h2><p><span class="chat-live-dot"></span>${members} members <span class="chat-head-sep">·</span> Section conversation</p></div>
          </div>
          <div class="chat-room-actions"><span class="chat-secure-label"><span>✦</span> Your section</span></div>
        </header>
        <div class="chat-guidance"><span>✧</span><p>Welcome to your section space. Keep conversations helpful, respectful and focused on learning.</p></div>
        <div class="chat-scroll" id="chat-scroll">${chatMessagesHtml()}</div>
        <form class="chat-input" id="chat-form">
          <label class="chat-attach" title="Attach study material" aria-label="Attach study material">＋<input type="file" id="chat-file" class="hidden"></label>
          <div class="chat-compose-field"><input id="chat-text" class="grow" placeholder="Write a message to your section…" autocomplete="off" aria-label="Write a message"><span class="chat-compose-hint">Enter to send · Shift + Enter for a new line</span></div>
          <button class="chat-send" type="submit" aria-label="Send message"><span>↑</span></button>
        </form>
      </section>
    </section>`;
};
Views.mount.section = () => {
  const scroll = $('#chat-scroll');
  if (scroll) scroll.scrollTop = scroll.scrollHeight;
  $$('[data-chat]').forEach((b) => b.onclick = () => openChat(asInt(b.dataset.chat)));
  $$('[data-view="groups"]').forEach((b) => b.onclick = () => { S.view = 'groups'; render(); });
  const form = $('#chat-form');
  if (form) form.onsubmit = (e) => {
    e.preventDefault();
    const box = $('#chat-text');
    const text = box.value;
    box.value = '';
    sendMessage(text).catch(() => toast('Message not sent. Check your connection.', true));
  };
  const text = $('#chat-text');
  if (text) text.onkeydown = (e) => {
    if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); form.requestSubmit(); }
  };
  const file = $('#chat-file');
  if (file) file.onchange = () => { sendChatFile(file.files[0]); file.value = ''; };
};

/* ----------------------------------------------------------------- exams */
Views.exams = () => {
  if (!S.active) return `${pageHead('Exams', 'Join a group to see exams')}${emptyNoGroup()}`;
  const now = new Date();
  const upcoming = S.exams.filter((e) => parseDay(e.exam_date) >= parseDay(dayKey(now)));
  const past = S.exams.filter((e) => parseDay(e.exam_date) < parseDay(dayKey(now))).reverse();
  const card = (e) => {
    const topics = S.examTopics.filter((t) => t.exam_id === e.id);
    const done = topics.filter((t) => t.done).length;
    return `<div class="card" style="margin-bottom:10px">
      <div class="between">
        <div class="grow">
          <div class="tiny muted">${esc(prettyDate(e.exam_date))} · ${esc(e.start_time.slice(0, 5))}${e.room ? ' · ' + esc(e.room) : ''}</div>
          <div style="font-weight:800;font-size:15px;margin-top:2px">${esc(e.subject)}</div>
          <div class="small muted">${esc(e.title || '')} ${e.duration_min ? '· ' + e.duration_min + ' min' : ''}</div>
        </div>
        <div class="row" style="gap:6px">
          <button class="btn small-btn ghost" data-topics="${e.id}">Topics${topics.length ? ` ${done}/${topics.length}` : ''}</button>
          ${e.created_by === S.me.id || isAdminOf(e.section_id) ? `<button class="icon-btn" data-edit-exam="${e.id}" title="Edit exam">✎</button>
          <button class="icon-btn" data-del-exam="${e.id}" title="Delete exam">🗑</button>` : ''}
        </div>
      </div>
    </div>`;
  };
  return `${pageHead('Exam schedule', 'Countdowns, rooms and your revision topics', `<button class="btn small-btn" data-add-exam>+ Add exam</button>`)}
    <div class="section-title">Upcoming</div>
    ${upcoming.length ? upcoming.map(card).join('') : `<div class="empty"><div class="big">◈</div><b>No exams set</b>Add one and your whole section gets a notification.</div>`}
    ${past.length ? `<div class="section-title">Past</div>${past.slice(0, 10).map(card).join('')}` : ''}`;
};
Views.mount.exams = () => {
  $$('[data-add-exam]').forEach((b) => b.onclick = () => openExamModal());
  $$('[data-edit-exam]').forEach((b) => b.onclick = () => {
    const exam = S.exams.find((x) => x.id === b.dataset.editExam);
    if (exam) openExamModal(exam);
  });
  $$('[data-del-exam]').forEach((b) => b.onclick = () => { if (confirm('Delete this exam?')) deleteExam(b.dataset.delExam); });
  $$('[data-topics]').forEach((b) => b.onclick = () => openTopicsModal(b.dataset.topics));
};

/* ----------------------------------------------------------- assignments */
Views.assignments = () => {
  if (!S.active) return `${pageHead('Assignments', 'Join a group to see assignments')}${emptyNoGroup()}`;
  const now = Date.now();
  const open = S.assignments.filter((a) => !a.submitted).sort((a, b) => new Date(a.due_at) - new Date(b.due_at));
  const done = S.assignments.filter((a) => a.submitted);
  const card = (a) => {
    const due = new Date(a.due_at);
    const late = due.getTime() < now;
    return `<div class="card" style="margin-bottom:10px">
      <div class="between">
        <div class="grow">
          <div class="tiny muted">${esc(a.subject)} · due ${esc(prettyDate(due))} ${due.toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })}${late && !a.submitted ? ' · overdue' : ''}</div>
          <div style="font-weight:800;font-size:15px;margin-top:2px">${esc(a.title)}</div>
          ${a.details ? `<div class="small muted" style="margin-top:3px">${esc(a.details)}</div>` : ''}
        </div>
        ${a.submitted
          ? `<span class="pill" style="background:rgba(34,193,166,.15);color:var(--mint)">Submitted</span>`
          : `<button class="btn small-btn" data-submit="${a.id}">Submit</button>`}
      </div>
    </div>`;
  };
  return `${pageHead('Assignments', 'Submit on time for +25 points', `<button class="btn small-btn" data-add-assignment>+ Add</button>`)}
    <div class="section-title">To submit</div>
    ${open.length ? open.map(card).join('') : `<div class="empty"><div class="big">✎</div><b>All clear</b>No pending assignments.</div>`}
    ${done.length ? `<div class="section-title">Submitted</div>${done.map(card).join('')}` : ''}`;
};
Views.mount.assignments = () => {
  $$('[data-add-assignment]').forEach((b) => b.onclick = openAssignmentModal);
  $$('[data-submit]').forEach((b) => b.onclick = () => {
    const a = S.assignments.find((x) => x.id === b.dataset.submit);
    if (a) submitAssignment(a);
  });
};

/* ------------------------------------------------------------ attendance */
Views.attendance = () => {
  const summary = myAttendanceSummary();
  const presentHrs = summary.reduce((a, s) => a + s.present, 0);
  const totalHrs = summary.reduce((a, s) => a + s.total, 0);
  const overall = totalHrs ? Math.round((presentHrs / totalHrs) * 100) : 0;
  const todayKey = dayKey(new Date());
  const key = S.attDate || todayKey;
  const day = parseDay(key);
  const classes = entriesForDay(day).filter((e) => e.kind === 'class');
  const groups = new Map();
  for (const e of classes) {
    const g = groups.get(e.subject) || { subject: e.subject, slots: [], hours: 0 };
    g.slots.push(e);
    g.hours += entryHours(e);
    groups.set(e.subject, g);
  }
  const dayMarked = {};
  for (const a of S.attendance) {
    if (String(a.on_date).slice(0, 10) === key) dayMarked[a.subject] = a;
  }
  const pending = S.attendance.filter((a) => a.status === 'pending');
  const markBtn = (label, status, g, rec) => {
    const active = rec && rec.status === status;
    const cls = active ? (status === 'present' ? 'done-pill' : 'soft') : status === 'cancelled' ? 'ghost' : 'soft';
    return `<button class="btn small-btn ${cls}" data-att-mark="${status}" data-att="${status}" data-subject="${esc(g.subject)}" data-key="${key}" data-hours="${g.hours}">${label}</button>`;
  };
  return `${pageHead('Attendance', 'Mark classes in hours and track your 75% warning')}
    <div class="stat-grid">
      <div class="stat"><b>${overall}%</b><span>Overall</span></div>
      <div class="stat"><b>${fmtHrs(presentHrs)}</b><span>Present hours</span></div>
      <div class="stat"><b>${fmtHrs(totalHrs)}</b><span>Hours logged</span></div>
      <div class="stat"><b>${summary.filter((s) => s.percent < 75).length}</b><span>Below 75%</span></div>
    </div>
    <div class="card tight between" style="margin-bottom:14px;gap:8px;flex-wrap:wrap">
      <button class="btn small-btn ghost" data-att-shift="-1" aria-label="Previous day">← Prev</button>
      <div class="grow" style="text-align:center">
        <div style="font-weight:700">${esc(prettyDay(day))}</div>
        <div class="tiny muted">${esc(day.toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' }))}</div>
      </div>
      <input id="att-date" type="date" value="${key}" style="width:auto" aria-label="Choose date">
      ${key !== todayKey ? '<button class="btn small-btn ghost" data-att-today>Today</button>' : ''}
      <button class="btn small-btn ghost" data-att-shift="1" aria-label="Next day">Next →</button>
    </div>
    <div class="section-title">Scheduled classes · ${esc(prettyDay(day))}</div>
    ${groups.size ? Array.from(groups.values()).map((g) => {
      const rec = dayMarked[g.subject];
      const slots = g.slots.map((e) => `<div class="tiny muted">${fmtRange(asInt(e.start_min), asInt(e.end_min))} · ${fmtHrs(entryHours(e))}${e.room ? ' · ' + esc(e.room) : ''}</div>`).join('');
      const statusLabel = rec ? `${esc(rec.status)} · ${fmtHrs(attendanceHours(rec))}` : `${fmtHrs(g.hours)} scheduled`;
      return `<div class="card tight" style="margin-bottom:8px">
        <div class="between"><b>${esc(g.subject)}</b><span class="pill"${rec && rec.status === 'present' ? ' style="background:rgba(43,212,164,.15);color:var(--mint)"' : rec && rec.status === 'absent' ? ' style="background:rgba(240,106,138,.15);color:var(--danger)"' : ''}>${statusLabel}</span></div>
        <div style="margin:6px 0 10px">${slots}</div>
        <div class="row" style="gap:6px;flex-wrap:wrap">
          ${markBtn(`Present · ${fmtHrs(g.hours)}`, 'present', g, rec)}
          ${markBtn(`Absent · ${fmtHrs(g.hours)}`, 'absent', g, rec)}
          ${markBtn('Cancelled', 'cancelled', g, rec)}
        </div>
      </div>`;
    }).join('') : `<div class="empty"><div class="big">☀</div><b>No classes scheduled for this date</b>Pick another day or add a class slot in Schedule.</div>`}
    ${pending.length ? `<div class="section-title">Waiting for you</div>
      ${pending.map((a) => `<div class="list-item"><div class="ico-box" style="background:rgba(255,138,76,.15)">?</div>
        <div class="grow"><div class="title">${esc(a.subject)}</div><div class="sub">${esc(prettyDate(a.on_date))} · ${fmtHrs(attendanceHours(a))} · class ended</div></div>
        <button class="btn small-btn soft" data-att="present" data-subject="${esc(a.subject)}" data-key="${String(a.on_date).slice(0, 10)}" data-hours="${attendanceHours(a)}">Present</button>
        <button class="btn small-btn ghost" data-att="absent" data-subject="${esc(a.subject)}" data-key="${String(a.on_date).slice(0, 10)}" data-hours="${attendanceHours(a)}">Absent</button>
      </div>`).join('')}` : ''}
    <div class="section-title">By subject</div>
    ${summary.length ? summary.map((s) => `<div class="card tight" style="margin-bottom:8px">
      <div class="between"><b>${esc(s.subject)}</b><span class="small ${s.percent < 75 ? 'muted' : ''}" style="${s.percent < 75 ? 'color:var(--danger)' : ''}">${s.percent}%</span></div>
      <div class="progress" style="margin:8px 0 6px"><i style="width:${s.percent}%;${s.percent < 75 ? 'background:var(--danger)' : ''}"></i></div>
      <div class="tiny muted">${fmtHrs(s.present)} present of ${fmtHrs(s.total)}${neededFor75(s) ? ` · attend ${fmtHrs(neededFor75(s))} more in a row to reach 75%` : ''}</div>
    </div>`).join('') : `<div class="empty"><div class="big">✓</div><b>No attendance yet</b>Mark a scheduled class as present or absent.</div>`}
    <div class="section-title">Log a class</div>
    <form class="card" id="att-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Data Structures"></label>
      <label class="field"><span>Date</span><input name="date" type="date" value="${key}" required></label>
      <label class="field"><span>Hours</span><input name="hours" type="number" min="0.5" step="0.5" value="1" required></label>
      <label class="field"><span>Status</span><select name="status"><option value="present">Present</option><option value="absent">Absent</option><option value="cancelled">Cancelled</option></select></label>
      <button class="btn block" type="submit">Save</button>
    </form>`;
};
Views.mount.attendance = () => {
  $$('[data-att-mark], [data-att]').forEach((b) => b.onclick = () =>
    markAttendance(b.dataset.subject, b.dataset.key, b.dataset.att, Number(b.dataset.hours)));
  $$('[data-att-shift]').forEach((b) => b.onclick = () => {
    const d = parseDay(S.attDate || dayKey(new Date()));
    d.setDate(d.getDate() + asInt(b.dataset.attShift));
    S.attDate = dayKey(d);
    render();
  });
  $$('[data-att-today]').forEach((b) => b.onclick = () => { S.attDate = null; render(); });
  const picker = $('#att-date');
  if (picker) picker.onchange = () => { if (picker.value) { S.attDate = picker.value; render(); } };
  const form = $('#att-form');
  if (form) form.onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(form);
    markAttendance(f.get('subject'), f.get('date'), f.get('status'), Number(f.get('hours')) || 1);
  };
};
function neededFor75(s) {
  let need = 0;
  while ((s.present + need) / (s.total + need) < 0.75 && need < 500) need += 1;
  return need;
}

/* ------------------------------------------------------------- resources */
Views.resources = () => {
  if (!S.active) return `${pageHead('Resources', 'Join a group to see resources')}${emptyNoGroup()}`;
  const cats = [['all', 'All'], ['notes', 'Notes'], ['pyqs', 'PYQs'], ['syllabus', 'Syllabus']];
  const subjects = Array.from(new Set(S.resources.map((r) => r.subject).filter(Boolean))).sort();
  const list = S.resources.filter((r) =>
    (S.resourceCat === 'all' || r.category === S.resourceCat) &&
    (S.resourceSubject === 'all' || r.subject === S.resourceSubject));
  return `${pageHead('Resources', 'Notes, PYQs and syllabus files from your section', `<button class="btn small-btn" data-add-resource>+ Upload</button>`)}
    <div class="wrap" style="margin-bottom:10px">${cats.map(([id, label]) => `<button class="chip ${S.resourceCat === id ? 'active' : ''}" data-cat="${id}">${label}</button>`).join('')}</div>
    <div class="row" style="margin-bottom:14px;gap:8px;flex-wrap:wrap">
      <input id="resource-search" class="grow" style="min-width:180px" placeholder="Search by title, subject or file name" value="" autocomplete="off">
      ${subjects.length > 1 ? `<select id="resource-subject" style="width:auto;min-width:150px"><option value="all">All subjects</option>${subjects.map((s) => `<option value="${esc(s)}" ${S.resourceSubject === s ? 'selected' : ''}>${esc(s)}</option>`).join('')}</select>` : ''}
    </div>
    <div id="resource-list">${list.length ? list.map((r) => `<div class="list-item resource-row" data-search="${esc(`${r.title || ''} ${r.subject || ''} ${r.file_name || ''}`.toLowerCase())}">
      <div class="ico-box" style="background:${hexA(subjectColor(r.subject), 0.16)};color:${subjectColor(r.subject)}">▤</div>
      <div class="grow">
        <div class="title ellipsis">${esc(r.title || r.file_name)}</div>
        <div class="sub">${esc(r.subject)} · ${esc(r.category)} · ${relative(r.created_at)}</div>
      </div>
      <button class="chip ${S.upvotes.has(r.id) ? 'active' : ''}" data-upvote="${r.id}">▲ ${asInt(r.upvotes)}</button>
      <a class="btn small-btn ghost" href="${esc(safeLink(r.file_url))}" target="_blank" rel="noopener">Open</a>
    </div>`).join('') : `<div class="empty"><div class="big">▤</div><b>No files here yet</b>Upload notes or PYQs for your section.</div>`}</div>
    ${list.length ? `<div id="resource-empty" class="empty hidden"><div class="big">⌕</div><b>No matches</b>Try a different search or subject.</div>` : ''}`;
};
function filterResourceDom() {
  const q = String((($('#resource-search') || {}).value) || '').trim().toLowerCase();
  let shown = 0;
  $$('#resource-list .resource-row').forEach((el) => {
    const match = !q || (el.dataset.search || '').includes(q);
    el.classList.toggle('hidden', !match);
    if (match) shown++;
  });
  const empty = $('#resource-empty');
  if (empty) empty.classList.toggle('hidden', shown > 0);
}
Views.mount.resources = () => {
  $$('[data-cat]').forEach((b) => b.onclick = () => { S.resourceCat = b.dataset.cat; render(); });
  const subject = $('#resource-subject');
  if (subject) subject.onchange = () => { S.resourceSubject = subject.value; render(); };
  const search = $('#resource-search');
  if (search) search.oninput = filterResourceDom;
  $$('[data-upvote]').forEach((b) => b.onclick = () => {
    const r = S.resources.find((x) => x.id === b.dataset.upvote);
    if (r) toggleUpvote(r);
  });
  $$('[data-add-resource]').forEach((b) => b.onclick = () => openResourceModal());
};

/* ---------------------------------------------------------------- doubts */
Views.doubts = () => {
  if (!S.active) return `${pageHead('Doubts', 'Join a group to ask doubts')}${emptyNoGroup()}`;
  const subjects = Array.from(new Set(S.doubts.map((d) => d.subject).filter(Boolean))).sort();
  const list = S.doubts.filter((d) => S.doubtSubject === 'all' || d.subject === S.doubtSubject);
  return `${pageHead('Doubts', 'Ask your section and accept the best answer', `<button class="btn small-btn" data-ask>+ Ask</button>`)}
    <div class="row" style="margin-bottom:10px;gap:8px;flex-wrap:wrap">
      <input id="doubt-search" class="grow" style="min-width:180px" placeholder="Search doubts" autocomplete="off">
    </div>
    ${subjects.length ? `<div class="wrap" style="margin-bottom:12px">
      <button class="chip ${S.doubtSubject === 'all' ? 'active' : ''}" data-doubt-subject="all">All</button>
      ${subjects.map((s) => `<button class="chip ${S.doubtSubject === s ? 'active' : ''}" data-doubt-subject="${esc(s)}">${esc(s)}</button>`).join('')}
    </div>` : ''}
    <div id="doubt-list">${list.length ? list.map((d) => {
      const answers = S.answers.filter((a) => a.doubt_id === d.id);
      const author = S.people.find((p) => p.id === d.user_id) || {};
      const accepted = answers.find((a) => a.id === d.accepted_answer_id);
      return `<div class="card doubt-card" style="margin-bottom:10px" data-doubt="${d.id}" data-search="${esc(`${d.title || ''} ${d.body || ''} ${d.subject || ''}`.toLowerCase())}">
        <div class="between" style="align-items:flex-start">
          <div class="grow">
            <div class="tiny muted">${esc(d.subject)} · ${esc(author.name || 'Student')} · ${relative(d.created_at)}</div>
            <div style="font-weight:800;font-size:15px;margin-top:2px">${esc(d.title)}</div>
            ${d.body ? `<div class="small muted" style="margin-top:4px">${esc(d.body)}</div>` : ''}
          </div>
          <div class="row" style="gap:6px">
            ${accepted ? `<span class="pill" style="background:rgba(34,193,166,.15);color:var(--mint)">Accepted</span>` : ''}
            <button class="btn small-btn ghost" data-open-doubt="${d.id}">${answers.length} answer${answers.length === 1 ? '' : 's'}</button>
          </div>
        </div>
      </div>`;
    }).join('') : `<div class="empty"><div class="big">?</div><b>No doubts yet</b>Ask the first question.</div>`}</div>
    ${list.length ? `<div id="doubt-empty" class="empty hidden"><div class="big">⌕</div><b>No matches</b>Try a different search or subject.</div>` : ''}`;
};
function filterDoubtDom() {
  const q = String((($('#doubt-search') || {}).value) || '').trim().toLowerCase();
  let shown = 0;
  $$('#doubt-list .doubt-card').forEach((el) => {
    const match = !q || (el.dataset.search || '').includes(q);
    el.classList.toggle('hidden', !match);
    if (match) shown++;
  });
  const empty = $('#doubt-empty');
  if (empty) empty.classList.toggle('hidden', shown > 0);
}
Views.mount.doubts = () => {
  $$('[data-ask]').forEach((b) => b.onclick = () => openDoubtModal());
  $$('[data-doubt-subject]').forEach((b) => b.onclick = () => { S.doubtSubject = b.dataset.doubtSubject; render(); });
  const search = $('#doubt-search');
  if (search) search.oninput = filterDoubtDom;
  $$('[data-open-doubt]').forEach((b) => b.onclick = () => openDoubt(b.dataset.openDoubt));
  $$('[data-doubt]').forEach((c) => c.onclick = (e) => {
    if (e.target.closest('button')) return;
    openDoubt(c.dataset.doubt);
  });
};
function openDoubt(id) {
  const d = S.doubts.find((x) => x.id === id);
  if (!d) return;
  const answers = S.answers.filter((a) => a.doubt_id === d.id);
  const author = S.people.find((p) => p.id === d.user_id) || {};
  const canAccept = d.user_id === S.me.id || (S.active && S.active.role === 'admin');
  openModal(`
    <div class="tiny muted">${esc(d.subject)} · ${esc(author.name || 'Student')} · ${esc(relative(d.created_at))}</div>
    <h3 style="margin-top:4px">${esc(d.title)}</h3>
    ${d.body ? `<div class="small muted" style="margin-bottom:14px">${esc(d.body)}</div>` : ''}
    ${answers.length ? answers.map((a) => {
      const who = S.people.find((p) => p.id === a.user_id) || {};
      const isAccepted = a.id === d.accepted_answer_id;
      return `<div class="card tight" style="margin-bottom:8px;${isAccepted ? 'border-color:var(--mint)' : ''}">
        <div class="tiny" style="color:${who.color || '#4c8dff'}">${esc(who.name || 'Student')}${isAccepted ? ' · accepted answer' : ''}</div>
        <div class="small" style="margin-top:3px">${esc(a.body)}</div>
        ${canAccept && !isAccepted ? `<button class="btn small-btn soft" style="margin-top:8px" data-accept="${a.id}">Accept answer</button>` : ''}
      </div>`;
    }).join('') : '<div class="small muted">No answers yet.</div>'}
    <form id="answer-form" style="margin-top:12px">
      <label class="field"><span>Your answer</span><textarea name="body" required placeholder="Help your classmate out…"></textarea></label>
      <button class="btn block" type="submit">Post answer</button>
    </form>`);
  const form = $('#answer-form');
  if (form) form.onsubmit = (e) => {
    e.preventDefault();
    answerDoubt(id, new FormData(form).get('body'));
  };
  $$('[data-accept]').forEach((b) => b.onclick = () => acceptAnswer(id, b.dataset.accept));
}

/* ------------------------------------------------------------------ rank */
Views.rank = () => {
  const scope = S.rankScope;
  const byId = {};
  S.people.forEach((p) => { byId[p.id] = p; });
  let rows = S.people.map((p) => ({
    id: p.id, name: p.name, color: p.color,
    points: scope === 'week' ? asInt(S.weekly[p.id]) : asInt(p.points),
  }));
  if (scope !== 'all' && S.active) {
    const memberIds = new Set(groupMembers().map((m) => m.id));
    rows = rows.filter((r) => memberIds.has(r.id));
  }
  rows.sort((a, b) => b.points - a.points);
  const mine = rows.findIndex((r) => r.id === S.me.id);
  return `${pageHead('Leaderboard', 'Points from study, classes, attendance and focus')}
    <div class="wrap" style="margin-bottom:14px">
      <button class="chip ${scope === 'group' ? 'active' : ''}" data-scope="group">This week · my group</button>
      <button class="chip ${scope === 'all' ? 'active' : ''}" data-scope="week">This week · all</button>
      <button class="chip ${scope === 'lifetime' ? 'active' : ''}" data-scope="lifetime">All time</button>
    </div>
    <div class="card">
      ${rows.length ? rows.map((r, i) => `<div class="rank-row ${r.id === S.me.id ? 'me' : ''}">
        <div class="pos">${i === 0 ? '🥇' : i === 1 ? '🥈' : i === 2 ? '🥉' : i + 1}</div>
        <div class="row">${avatarHtml(r.name, r.color, 30)}<b class="small">${esc(r.name)}${r.id === S.me.id ? ' · you' : ''}</b></div>
        <b class="small">${r.points} pts</b>
      </div>`).join('') : '<div class="empty"><div class="big">♛</div><b>No ranking yet</b>Join a group and start earning.</div>'}
    </div>
    ${mine >= 0 ? `<p class="small muted" style="margin-top:10px">You are #${mine + 1} of ${rows.length}.</p>` : ''}`;
};
Views.mount.rank = () => {
  $$('[data-scope]').forEach((b) => b.onclick = () => {
    const v = b.dataset.scope;
    S.rankScope = v === 'week' ? 'all' : v === 'lifetime' ? 'lifetime' : v === 'all' ? 'week' : 'group';
    render();
  });
};

/* ----------------------------------------------------------------- stats */
Views.stats = () => {
  const week = [];
  for (let i = 6; i >= 0; i--) {
    const d = new Date(); d.setDate(d.getDate() - i);
    week.push({ key: dayKey(d), label: WEEK[weekdayIndex(d)], points: S.pointsByDay[dayKey(d)] || 0 });
  }
  const max = Math.max(10, ...week.map((w) => Math.abs(w.points)));
  const summary = myAttendanceSummary();
  const overall = summary.length
    ? Math.round(summary.reduce((a, s) => a + s.present, 0) / summary.reduce((a, s) => a + s.total, 0) * 100) : 0;
  const weekStart = startOfWeek(new Date());
  const weekKeys = [];
  for (let i = 0; i < 7; i++) { const d = new Date(weekStart); d.setDate(d.getDate() + i); weekKeys.push(dayKey(d)); }
  const entryMinutes = (e) => Math.max(0, asInt(e.end_min) - asInt(e.start_min));
  const plannedMin = visibleEntries().reduce((a, e) => a + entryMinutes(e), 0);
  const completedMin = visibleEntries().reduce((a, e) => {
    const idx = asInt(e.weekday) - 1;
    return a + (weekKeys[idx] && isDoneOn(e, weekKeys[idx]) ? entryMinutes(e) : 0);
  }, 0);
  const focusMinWeek = S.focusSessions
    .filter((f) => weekKeys.includes(String(f.on_date || '').slice(0, 10)))
    .reduce((a, f) => a + asInt(f.minutes), 0);
  const hours = (m) => `${Math.floor(m / 60)}h ${String(m % 60).padStart(2, '0')}m`;
  const activeDays = new Set();
  S.completions.forEach((m) => { const k = String(m).split('|')[1]; if (k) activeDays.add(k); });
  S.attendance.forEach((a) => { if (a.status === 'present') activeDays.add(String(a.on_date).slice(0, 10)); });
  S.focusSessions.forEach((f) => { if (f.on_date) activeDays.add(String(f.on_date).slice(0, 10)); });
  const calStart = new Date(weekStart); calStart.setDate(calStart.getDate() - 7 * 11);
  const todayK = dayKey(new Date());
  const calCells = [];
  for (let i = 0; i < 12 * 7; i++) {
    const d = new Date(calStart); d.setDate(d.getDate() + i);
    const k = dayKey(d);
    const future = k > todayK;
    calCells.push(`<i class="cal-cell" style="background:${future ? 'transparent' : activeDays.has(k) ? 'var(--mint)' : 'rgba(42,42,66,.75)'};${k === todayK ? 'outline:1.5px solid var(--primary)' : ''}"></i>`);
  }
  const compareBar = (label, value) => `<div style="margin-bottom:12px">
    <div class="between"><span class="small muted">${label}</span><b class="small">${hours(value)}</b></div>
    <div class="progress" style="margin-top:6px"><i style="width:${plannedMin > 0 ? Math.min(100, Math.round(value / plannedMin * 100)) : 0}%"></i></div>
  </div>`;
  return `${pageHead('Stats', 'Your points, streak, focus and badges')}
    <div class="stat-grid">
      <div class="stat"><b>${asInt(S.me.points)}</b><span>Lifetime points</span></div>
      <div class="stat"><b>${asInt(S.weekly[S.me.id])}</b><span>This week</span></div>
      <div class="stat"><b>${streakDays()}</b><span>Day streak</span></div>
      <div class="stat"><b>${overall}%</b><span>Attendance</span></div>
    </div>
    <div class="section-title">Points this week</div>
    <div class="card">
      <div class="row" style="align-items:flex-end;gap:10px;height:130px">
        ${week.map((w) => `<div class="grow" style="text-align:center;display:flex;flex-direction:column;justify-content:flex-end;height:100%">
          <div class="tiny muted" style="margin-bottom:4px">${w.points}</div>
          <div style="height:${Math.max(3, Math.round((Math.abs(w.points) / max) * 90))}px;background:${w.points >= 0 ? 'var(--grad)' : 'var(--danger)'};border-radius:6px"></div>
          <div class="tiny muted" style="margin-top:6px">${w.label}</div>
        </div>`).join('')}
      </div>
    </div>
    <div class="section-title">Streak calendar</div>
    <div class="card">
      <div class="tiny muted" style="margin-bottom:10px">Last 12 weeks · ${activeDays.size} active day${activeDays.size === 1 ? '' : 's'}</div>
      <div class="cal-grid">${calCells.join('')}</div>
    </div>
    <div class="section-title">Planned vs completed</div>
    <div class="card">
      ${compareBar('Planned this week', plannedMin)}
      ${compareBar('Slots completed', completedMin)}
      ${compareBar('Focus sessions', focusMinWeek)}
    </div>
    <div class="section-title">Focus timer</div>
    <div class="card between" style="flex-wrap:wrap;gap:10px">
      <div class="grow" style="min-width:200px">
        <b class="small">Pomodoro focus timer</b>
        <div class="small muted">25/5 or 50/10 blocks, automatic breaks and saved sessions.</div>
      </div>
      <button class="btn small-btn" data-view="focus">Open focus timer</button>
    </div>
    <div class="section-title">Badges</div>
    <div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px">
      ${S.achievements.map((a) => `<div class="badge-tile ${S.myBadges.has(a.code) ? '' : 'locked'}">
        <div class="emoji">${badgeEmoji(a.icon)}</div><b>${esc(a.title)}</b><span>${esc(a.description)}</span>
      </div>`).join('') || '<div class="card muted small">Badges load when the schema is installed.</div>'}
    </div>`;
};
Views.mount.stats = () => {
  $$('[data-view]').forEach((b) => b.onclick = () => { S.view = b.dataset.view; render(); });
};
function badgeEmoji(icon) {
  return ({ fire: '🔥', check: '✅', assignment: '📝', trophy: '🏆', star: '⭐' })[icon] || '⭐';
}

/* --------------------------------------------------------- notifications */
Views.notifications = () => {
  const unread = S.notifications.filter((n) => !n.is_read).length;
  return `${pageHead('Notifications', `${unread} unread · ${S.notifications.length} total`,
    unread ? `<button class="btn small-btn ghost" data-read-all>Mark all read</button>` : '')}
    ${S.notifications.length ? S.notifications.map((n) => `<div class="list-item" style="${n.is_read ? 'opacity:.65' : ''}">
      <div class="ico-box" style="background:var(--primary-soft);color:#cfc4ff">${notifIcon(n.kind)}</div>
      <div class="grow"><div class="title">${esc(n.title)}</div><div class="sub">${esc(n.body || '')}</div></div>
      <div class="tiny muted" style="white-space:nowrap">${esc(relative(n.created_at))}</div>
    </div>`).join('') : `<div class="empty"><div class="big">◉</div><b>All quiet</b>Exam dates, timetable changes, assignments and chat messages land here.</div>`}`;
};
Views.mount.notifications = () => {
  markNotificationsRead();
  $$('[data-read-all]').forEach((b) => b.onclick = () => { markNotificationsRead().then(render); });
};
function notifIcon(kind) {
  return ({ exam: '◈', assignment: '✎', timetable: '▦', referral: '🎁', mention: '@', chat: '💬', doubt: '?' })[kind] || '◉';
}

/* ---------------------------------------------------------------- groups */
Views.groups = () => `${pageHead('Your groups', 'Join more than one and switch any time',
  `<button class="btn small-btn" data-create-group>+ Create</button>
   <button class="btn small-btn ghost" data-join-group>Join</button>`)}
  ${S.groups.length ? S.groups.map((g) => `<div class="card" style="margin-bottom:10px">
    <div class="between">
      <div class="grow">
        <div class="row"><b>${esc(g.name)}</b>${g.is_active ? '<span class="pill" style="background:var(--primary-soft);color:#cfc4ff">active</span>' : ''}</div>
        <div class="small muted">${esc(g.branch || 'General')} · Year ${esc(g.year)} · ${asInt(g.member_count)} members · ${esc(g.role)}</div>
        ${g.invite_code ? `<div class="small" style="margin-top:6px">Invite code: <span class="copy-code">${esc(g.invite_code)}</span></div>` : ''}
      </div>
      <div class="row" style="gap:6px;flex-wrap:wrap;justify-content:flex-end">
        ${g.is_active && g.role === 'admin' ? `<button class="btn small-btn ghost" data-members>Members</button>
          <button class="btn small-btn ghost" data-reset-code="${g.id}" title="Reset invite code">↻ Code</button>` : ''}
        ${g.is_active ? '' : `<button class="btn small-btn" data-switch-group="${g.id}">Switch</button>`}
        <button class="icon-btn" data-leave-group="${g.id}" title="Leave group">⏻</button>
      </div>
    </div>
  </div>`).join('') : `<div class="empty"><div class="big">◍</div><b>No group yet</b>Join your section with an invite code, or create a new group.</div>`}
  <div class="section-title">Find a group</div>
  <form class="card" id="join-form">
    <label class="field"><span>Invite code or invite link</span><input name="code" required placeholder="e.g. A1B2C3D4"></label>
    <button class="btn block" type="submit">Join group</button>
  </form>`;
Views.mount.groups = () => {
  $$('[data-switch-group]').forEach((b) => b.onclick = () => switchGroup(asInt(b.dataset.switchGroup)));
  $$('[data-leave-group]').forEach((b) => b.onclick = () => {
    if (confirm('Leave this group? You can join again with the invite code.')) leaveGroup(asInt(b.dataset.leaveGroup));
  });
  $$('[data-create-group]').forEach((b) => b.onclick = () => openCreateGroupModal());
  $$('[data-join-group]').forEach((b) => b.onclick = () => $('#join-form') && $('#join-form').scrollIntoView({ behavior: 'smooth' }));
  $$('[data-members]').forEach((b) => b.onclick = () => openMembersModal());
  $$('[data-reset-code]').forEach((b) => b.onclick = () => {
    if (confirm('Reset the invite code? The old code will stop working.')) regenerateInviteCode(b.dataset.resetCode);
  });
  const form = $('#join-form');
  if (form) form.onsubmit = (e) => { e.preventDefault(); joinGroup(new FormData(form).get('code')); };
};

function openMembersModal() {
  if (!S.active) { toast('Join a group first.', true); return; }
  const admin = S.active.role === 'admin';
  const members = S.members.length ? S.members : groupMembers();
  const others = members.filter((m) => (m.id || '') !== S.me.id && !m.is_me);
  openModal(`<h3>Members · ${esc(S.active.name)}</h3>
    <div class="small muted" style="margin-bottom:10px">${members.length} member${members.length === 1 ? '' : 's'}</div>
    ${members.map((m) => {
      const name = m.name || 'Student';
      const isMe = m.id === S.me.id || m.is_me;
      const role = m.role || 'student';
      return `<div class="list-item">
        ${avatarHtml(name, m.color || '#7c5cff', 34)}
        <div class="grow">
          <div class="title ellipsis">${esc(name)}${isMe ? ' · you' : ''}</div>
          <div class="sub">${role === 'admin' ? 'Section admin' : 'Student'} · ${asInt(m.points)} pts</div>
        </div>
        ${admin && !isMe ? `<div class="row" style="gap:4px">
          <button class="btn small-btn ghost" data-member-role="${esc(m.id)}" data-role="${role === 'admin' ? 'student' : 'admin'}">${role === 'admin' ? 'Demote' : 'Promote'}</button>
          <button class="btn small-btn ghost" data-member-remove="${esc(m.id)}" title="Remove member">✕</button>
        </div>` : ''}
      </div>`;
    }).join('')}
    ${admin && others.length ? `<div class="section-title" style="margin-top:14px">Transfer ownership</div>
      <p class="tiny muted" style="margin-bottom:8px">The new owner becomes the primary admin of this group.</p>
      <div class="wrap">${others.slice(0, 10).map((m) => `<button class="btn small-btn ghost" data-member-transfer="${esc(m.id)}">${esc(m.name || 'Student')}</button>`).join('')}</div>` : ''}
    <div class="modal-actions"><button class="btn ghost grow" type="button" data-close="1">Close</button></div>`);
  $$('[data-member-role]').forEach((b) => b.onclick = () => setMemberRole(b.dataset.memberRole, b.dataset.role));
  $$('[data-member-remove]').forEach((b) => b.onclick = () => {
    if (confirm('Remove this member from the group?')) removeMember(b.dataset.memberRemove);
  });
  $$('[data-member-transfer]').forEach((b) => b.onclick = () => {
    if (confirm('Make this member the owner?')) transferOwnership(b.dataset.memberTransfer);
  });
}

function emptyNoGroup() {
  return `<div class="empty"><div class="big">◍</div><b>No group yet</b>Join a group to use this section.<div style="margin-top:16px"><button class="btn" onclick="S.view='groups';render()">Your groups</button></div></div>`;
}

/* -------------------------------------------------------------- settings */
Views.settings = () => `${pageHead('Settings', 'Profile, downloads and your data')}
  <div class="card" style="margin-bottom:10px">
    <div class="between">
      <div class="row">${avatarHtml(S.me.name, S.me.color, 44)}<div><b>${esc(S.me.name)}</b><div class="small muted">${esc(S.me.email || '')}</div></div></div>
      <button class="btn small-btn ghost" data-edit-name>Edit</button>
    </div>
    <div class="row" style="margin-top:12px;gap:8px">
      <span class="pill" style="background:rgba(245,196,81,.14);color:var(--gold)">★ ${asInt(S.me.points)} points</span>
      ${S.me.referral_code ? `<span class="pill" style="background:var(--surface-hi);color:var(--muted)">Referral ${esc(S.me.referral_code)}</span>` : ''}
    </div>
  </div>
  <div class="section-title">Refer a classmate</div>
  <div class="card" style="margin-bottom:10px">
    <div class="between">
      <div class="grow"><b class="small">Your referral code</b>
        <div class="small muted">You and your friend both get +100 points.</div>
      </div>
      <span class="copy-code">${esc(S.me.referral_code || '——————')}</span>
    </div>
    <div class="row" style="margin-top:10px;gap:8px;flex-wrap:wrap">
      <button class="btn small-btn ghost" data-copy-referral>Copy code</button>
      <button class="btn small-btn ghost" data-copy-invite>Copy invite message</button>
    </div>
  </div>
  <div class="section-title">Reminders</div>
  <div class="card">
    <div class="between">
      <div class="grow"><b class="small">Class reminders in this browser</b>
        <div class="small muted">Classes ring 30 minutes before and at the start. Study blocks ring at the start.</div>
      </div>
      <button class="btn small-btn ${remindersOn() ? 'ghost' : ''}" data-reminders="${remindersOn() ? 'off' : 'on'}">${remindersOn() ? 'On' : 'Turn on'}</button>
    </div>
    <p class="tiny muted" style="margin-top:10px">Reminders work while a Padhora tab is open. Allow notifications when your browser asks.${remindersOn() ? ' <button class="btn small-btn ghost" style="margin-left:6px" data-test-reminder>Send a test</button>' : ''}</p>
  </div>
  <div class="section-title">Get the app</div>
  ${downloadsHtml()}
  <div class="section-title">Data</div>
  <div class="card" style="margin-bottom:10px">
    <div class="between"><div><b class="small">Export to calendar (.ics)</b><div class="small muted">Weekly classes, study blocks and upcoming exams.</div></div>
      <button class="btn small-btn ghost" data-export-ics>Download</button></div>
  </div>
  <div class="card">
    <div class="between"><div><b class="small">Archive semester</b><div class="small muted">Snapshot this term, then clear it. Lifetime points stay.</div></div>
      <button class="btn small-btn ghost" data-archive>Archive</button></div>
  </div>
  <div class="section-title">Past semesters</div>
  ${S.archives.length ? S.archives.map((a) => `<div class="list-item">
    <div class="ico-box" style="background:var(--primary-soft);color:#cfc4ff">▥</div>
    <div class="grow"><div class="title ellipsis">${esc(a.label || 'Semester')}</div>
    <div class="sub">Archived ${esc(prettyDate(a.created_at))}</div></div>
  </div>`).join('') : '<div class="card muted small">No archives yet. Archive your current semester to keep a read-only copy.</div>'}
  <div class="section-title">Account</div>
  <button class="btn ghost block" data-signout>Sign out</button>`;
Views.mount.settings = () => {
  $$('[data-reminders]').forEach((b) => b.onclick = () => setReminders(b.dataset.reminders === 'on'));
  $$('[data-test-reminder]').forEach((b) => b.onclick = testReminder);
  $$('[data-export-ics]').forEach((b) => b.onclick = exportCalendar);
  $$('[data-edit-name]').forEach((b) => b.onclick = () => {
    openModal(`<h3>Your name</h3>
      <form id="name-form"><label class="field"><span>Name</span><input name="name" value="${esc(S.me.name)}" required></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Save</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div></form>`);
    $('#name-form').onsubmit = (e) => { e.preventDefault(); saveName(new FormData(e.target).get('name')); };
  });
  $$('[data-archive]').forEach((b) => b.onclick = () => {
    const label = prompt('Name this archive', 'Semester ' + new Date().getFullYear());
    if (label !== null) archiveSemester(label);
  });
  $$('[data-signout]').forEach((b) => b.onclick = () => { if (confirm('Sign out?')) signOut(); });
  $$('[data-copy-referral]').forEach((b) => b.onclick = () => {
    const code = S.me.referral_code || '';
    if (!code) { toast('No referral code yet.', true); return; }
    copyText(code).then(() => toast('Referral code copied'));
  });
  $$('[data-copy-invite]').forEach((b) => b.onclick = () => {
    const code = S.me.referral_code || '';
    copyText(`Join me on Padhora — plan your timetable, get reminders automatically and earn points with your section. Use my code ${code} when you sign up. We both get 100 points!`)
      .then(() => toast('Invite message copied — paste it in your class group'));
  });
};
function copyText(text) {
  if (navigator.clipboard && navigator.clipboard.writeText) return navigator.clipboard.writeText(text);
  const ta = document.createElement('textarea');
  ta.value = text;
  document.body.appendChild(ta);
  ta.select();
  try { document.execCommand('copy'); } catch (_) {}
  ta.remove();
  return Promise.resolve();
}

/* ---------------------------------------------------------------- modals */
function entrySummary(entry) {
  if (entry.kind === 'study') {
    return entry.start_date ? `Every day from ${prettyDate(entry.start_date)}` : 'Every day';
  }
  if (entry.is_repeating === false) {
    return entry.start_date ? `${prettyDate(entry.start_date)} only` : WEEK_FULL[asInt(entry.weekday) - 1];
  }
  return `${WEEK_FULL[asInt(entry.weekday) - 1]} · weekly`;
}

/// Asks the student to apply an edit to one day or to every day of a series.
function askEditScope(entry, key) {
  const dateLabel = parseDay(key).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' });
  const body = entry.kind === 'study'
    ? `This study block runs every day. You can change only ${dateLabel} or every day from its start date.`
    : `This class repeats. You can change only ${dateLabel} or the whole series.`;
  return new Promise((resolve) => {
    const host = $('#modal-root');
    const overlay = document.createElement('div');
    overlay.innerHTML = `<div class="modal-back" style="z-index:70"><div class="modal">
      <h3>Apply this change to…</h3>
      <p class="small muted" style="margin-bottom:14px">${esc(body)}</p>
      <div class="modal-actions">
        <button class="btn ghost" type="button" data-edit-scope="cancel">Keep editing</button>
        <button class="btn soft" type="button" data-edit-scope="day">This day only</button>
        <button class="btn" type="button" data-edit-scope="all">All days</button>
      </div>
    </div></div>`;
    const el = overlay.firstElementChild;
    host.appendChild(el);
    const finish = (value) => { el.remove(); resolve(value); };
    el.querySelectorAll('[data-edit-scope]').forEach((b) => {
      b.onclick = () => finish(b.dataset.editScope === 'cancel' ? null : b.dataset.editScope);
    });
    el.addEventListener('click', (ev) => { if (ev.target === el) finish(null); });
  });
}

/// Asks whether to remove one day or every day of a series.
function askDeleteEntry(entry, key) {
  const series = isSeriesEntry(entry);
  const dateLabel = parseDay(key).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' });
  const body = series
    ? (entry.kind === 'study'
      ? `This study block runs every day. Remove only ${dateLabel} or every day?`
      : `This class repeats. Remove only ${dateLabel} or the whole series?`)
    : 'This one-off slot will be removed.';
  openModal(`<h3>${entry.kind === 'study' ? 'Remove study block?' : 'Remove class?'}</h3>
    <p class="small" style="margin-bottom:8px">${esc(entry.subject)} · ${fmtRange(asInt(entry.start_min), asInt(entry.end_min))}${entry.topic ? ' · ' + esc(entry.topic) : ''}</p>
    <p class="small muted" style="margin-bottom:8px">${esc(body)}${entry.is_shared ? ' Shared section slots disappear for everyone.' : ''}</p>
    <p class="tiny muted" style="margin-bottom:12px">Points from completed runs are taken back.</p>
    <div class="modal-actions">
      <button class="btn ghost" type="button" data-close="1">Keep</button>
      ${series ? '<button class="btn soft" type="button" data-del-scope="day">This day only</button>' : ''}
      <button class="btn" type="button" data-del-scope="all" style="background:var(--danger)">${series ? 'All days' : 'Remove'}</button>
    </div>`);
  $$('[data-del-scope]').forEach((b) => b.onclick = () => {
    if (b.dataset.delScope === 'day') deleteEntryOccurrence(entry, key);
    else deleteEntry(entry.id);
  });
}

function openEntryModal(entry = null, occurrenceKey = null) {
  const editing = Boolean(entry);
  if (!editing && !S.active && !S.me.section_id) {
    toast('Join a group first, or keep a solo schedule from the Groups tab.', true);
    return;
  }
  const canShare = !editing && S.active && S.active.role === 'admin';
  const baseKey = occurrenceKey || selectedDateKey();
  const startDateValue = entry
    ? (entry.start_date ? String(entry.start_date).slice(0, 10) : baseKey)
    : baseKey;
  const endDateValue = entry && entry.end_date ? String(entry.end_date).slice(0, 10) : '';
  const kindValue = entry ? (entry.kind || 'class') : 'study';
  const repeatingValue = entry ? entry.is_repeating !== false : true;
  const startValue = entry ? toTimeValue(asInt(entry.start_min)) : '09:00';
  const endValue = entry ? toTimeValue(asInt(entry.end_min)) : '10:00';
  const startWeekday = weekdayIndex(parseDay(startDateValue)) + 1;
  const selectedDays = new Set([entry ? asInt(entry.weekday) : startWeekday]);
  const daysHtml = WEEK.map((d, i) => `<label class="chip" style="cursor:pointer"><input type="checkbox" name="day" value="${i + 1}" ${selectedDays.has(i + 1) ? 'checked' : ''} style="width:auto;margin-right:4px">${d}</label>`).join('');
  openModal(`<h3>${editing ? 'Edit study slot' : 'Plan a study slot'}</h3>
    <p class="tiny muted" id="entry-kind-note" style="margin-bottom:8px"></p>
    <form id="entry-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Operating Systems" value="${esc(entry ? entry.subject : '')}"></label>
      <label class="field"><span id="entry-topic-label">Topic</span><input name="topic" placeholder="e.g. Deadlocks" value="${esc(entry && entry.topic ? entry.topic : '')}"></label>
      <label class="field"><span>Kind</span><select name="kind" id="entry-kind"><option value="study" ${kindValue === 'study' ? 'selected' : ''}>Study block</option><option value="class" ${kindValue === 'class' ? 'selected' : ''}>Class</option></select></label>
      <div class="row" style="gap:10px">
        <label class="field grow"><span id="entry-start-label">Starts from</span><input name="startDate" id="entry-start-date" type="date" required value="${esc(startDateValue)}"></label>
        <label class="field grow"><span id="entry-end-label">Runs until</span><input name="endDate" id="entry-end-date" type="date" value="${esc(endDateValue)}"></label>
      </div>
      <div id="entry-class-options">
        <label class="field"><span>Repeat weekly</span>
          <label class="chip" style="cursor:pointer"><input type="checkbox" name="repeating" id="entry-repeating" ${repeatingValue ? 'checked' : ''} style="width:auto;margin-right:6px">Same class every week</label></label>
        <label class="field" id="entry-days-field"><span>${editing ? 'Day' : 'Repeat on these days'}</span><div class="wrap" id="entry-day-chips">${daysHtml}</div></label>
      </div>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Start</span><input name="start" type="time" value="${esc(startValue)}" required></label>
        <label class="field grow"><span>End</span><input name="end" type="time" value="${esc(endValue)}" required></label>
      </div>
      <label class="field"><span>Room (optional)</span><input name="room" placeholder="e.g. B-204" value="${esc(entry && entry.room ? entry.room : '')}"></label>
      ${canShare ? `<label class="field"><span>Share with section</span>
        <label class="chip" style="cursor:pointer"><input type="checkbox" name="shared" style="width:auto;margin-right:6px">Every member gets this class</label></label>` : ''}
      <p class="tiny muted" id="entry-save-note" style="margin-bottom:6px"></p>
      <div class="modal-actions"><button class="btn grow" type="submit">${editing ? 'Save changes' : 'Add slot'}</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  const kindEl = $('#entry-kind');
  const repeatingEl = $('#entry-repeating');
  const startEl = $('#entry-start-date');
  const endEl = $('#entry-end-date');
  const dayInputs = () => $$('#entry-day-chips input[name="day"]');
  const syncForm = () => {
    const isStudy = kindEl.value === 'study';
    const repeating = repeatingEl.checked;
    $('#entry-class-options').classList.toggle('hidden', isStudy);
    $('#entry-days-field').classList.toggle('hidden', !(!isStudy && repeating));
    $('#entry-kind-note').textContent = isStudy
      ? 'Study blocks run every day from the start date. Add a topic so you know what to study.'
      : (repeating
        ? 'Classes repeat weekly from the start date. Pick the days and an optional end date.'
        : 'One-off class: it shows only on its first day.');
    $('#entry-topic-label').textContent = isStudy ? 'Topic (important)' : 'Topic (optional)';
    $('#entry-start-label').textContent = isStudy ? 'Starts from' : 'First day';
    $('#entry-end-label').textContent = isStudy ? 'Runs until' : (repeating ? 'Repeat until' : 'Ends on');
    if (isStudy || !repeating) {
      const wd = weekdayIndex(parseDay(startEl.value || startDateValue)) + 1;
      dayInputs().forEach((c) => { c.checked = asInt(c.value) === wd; });
    }
    $('#entry-save-note').textContent = editing
      ? (isSeriesEntry(entry) ? 'You can choose this day only on save.' : 'Changes apply to this slot.')
      : 'Study blocks are daily. Classes can repeat every week or run once.';
  };
  kindEl.onchange = syncForm;
  repeatingEl.onchange = syncForm;
  startEl.onchange = () => {
    if (endEl.value && endEl.value < startEl.value) endEl.value = '';
    syncForm();
  };
  dayInputs().forEach((c) => c.onchange = () => {
    if (editing && c.checked) dayInputs().forEach((o) => { if (o !== c) o.checked = false; });
  });
  syncForm();
  $('#entry-form').onsubmit = async (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    const subject = (f.get('subject') || '').trim();
    if (!subject) { toast('Give the slot a subject first.', true); return; }
    const kind = f.get('kind');
    const startDate = f.get('startDate') || startDateValue;
    const endDate = f.get('endDate') || '';
    const repeating = kind === 'class' ? Boolean(f.get('repeating')) : false;
    const startWeekday = weekdayIndex(parseDay(startDate)) + 1;
    let days = f.getAll('day').map(Number);
    if (kind === 'study' || !repeating) days = [startWeekday];
    if (!days.length) { toast('Pick at least one day.', true); return; }
    const startMin = toMin(f.get('start')), endMin = toMin(f.get('end'));
    if (endMin <= startMin) { toast('End time must be after the start.', true); return; }
    if (endDate && endDate < startDate) { toast('End date must be on or after the start date.', true); return; }
    const data = {
      subject, topic: (f.get('topic') || '').trim(), weekdays: days,
      startMin, endMin, kind, room: (f.get('room') || '').trim(),
      shared: Boolean(f.get('shared')), repeating, startDate, endDate: endDate || null,
    };
    if (editing) {
      let scope = 'all';
      if (isSeriesEntry(entry) && occurrenceKey) {
        const picked = await askEditScope(entry, occurrenceKey);
        if (!picked) return;
        scope = picked;
      }
      if (scope === 'day') {
        updateEntryOccurrence(entry, occurrenceKey, data);
      } else {
        updateEntry(entry.id, {
          ...data,
          weekday: kind === 'study' ? startWeekday : (repeating ? days[0] : startWeekday),
        });
      }
    } else {
      addEntry(data);
    }
  };
}

function openExamModal(exam = null) {
  if (!S.active) { toast('Join a group first.', true); return; }
  const editing = Boolean(exam);
  const startTime = exam ? String(exam.start_time || '09:00').slice(0, 5) : '09:00';
  openModal(`<h3>${editing ? 'Edit exam' : 'Add an exam'}</h3>
    <form id="exam-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. DBMS" value="${esc(exam ? exam.subject : '')}"></label>
      <label class="field"><span>Title (optional)</span><input name="title" placeholder="e.g. Mid semester" value="${esc(exam && exam.title ? exam.title : '')}"></label>
      <label class="field"><span>Date</span><input name="date" type="date" required value="${esc(exam ? String(exam.exam_date).slice(0, 10) : '')}"></label>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Start</span><input name="start" type="time" value="${esc(startTime)}" required></label>
        <label class="field grow"><span>Duration (min)</span><input name="duration" type="number" value="${exam ? asInt(exam.duration_min) || 120 : 120}" min="15" step="15"></label>
      </div>
      <label class="field"><span>Room (optional)</span><input name="room" placeholder="e.g. Hall 2" value="${esc(exam && exam.room ? exam.room : '')}"></label>
      <div class="modal-actions"><button class="btn grow" type="submit">${editing ? 'Save changes' : 'Add exam'}</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#exam-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    const data = {
      subject: f.get('subject').trim(), title: (f.get('title') || '').trim(), date: f.get('date'),
      startMin: toMin(f.get('start')), durationMin: asInt(f.get('duration')) || 120, room: (f.get('room') || '').trim(),
    };
    if (editing) updateExam(exam.id, data);
    else addExam(data);
  };
}

function openTopicsModal(examId) {
  const exam = S.exams.find((e) => e.id === examId);
  if (!exam) return;
  const topics = S.examTopics.filter((t) => t.exam_id === examId);
  openModal(`<h3>Revision topics · ${esc(exam.subject)}</h3>
    <div class="small muted" style="margin-bottom:10px">Paste one syllabus topic per line. Tick topics as you finish them.</div>
    <form id="topics-form">
      <label class="field"><span>Topics</span><textarea name="topics" placeholder="Deadlocks\nNormalisation\nTCP handshake"></textarea></label>
      <button class="btn block" type="submit">Add topics</button>
    </form>
    <div style="margin-top:14px">
      ${topics.length ? topics.map((t) => `<label class="list-item" style="cursor:pointer">
        <input type="checkbox" style="width:auto" ${t.done ? 'checked' : ''} data-topic="${t.id}">
        <div class="grow small" style="${t.done ? 'text-decoration:line-through;opacity:.6' : ''}">${esc(t.title)}</div>
      </label>`).join('') : '<div class="small muted">No topics yet.</div>'}
    </div>
    ${topics.some((t) => !t.done) ? `<div class="card tight" style="margin-top:12px">
      <b class="small">Revision plan</b>
      <div class="small muted" style="margin:3px 0 8px">Adds 45-minute study blocks in your free windows before the exam, and skips exam day.</div>
      <button class="btn small-btn block" data-plan-exam="${esc(examId)}">Generate study blocks</button>
    </div>` : ''}
    <div class="modal-actions"><button class="btn ghost grow" type="button" data-close="1">Close</button></div>`);
  $('#topics-form').onsubmit = (e) => {
    e.preventDefault();
    addExamTopics(examId, new FormData(e.target).get('topics')).then(() => openTopicsModal(examId));
  };
  $$('[data-topic]').forEach((b) => b.onchange = () => {
    const t = topics.find((x) => x.id === b.dataset.topic);
    if (t) toggleExamTopic(t).then(() => openTopicsModal(examId));
  });
  $$('[data-plan-exam]').forEach((b) => b.onclick = () => generateRevisionPlan(b.dataset.planExam));
}

function openAssignmentModal() {
  if (!S.active) { toast('Join a group first.', true); return; }
  const due = new Date(Date.now() + 86400000);
  const local = new Date(due.getTime() - due.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
  openModal(`<h3>Add an assignment</h3>
    <form id="assignment-form">
      <label class="field"><span>Subject</span><input name="subject" required></label>
      <label class="field"><span>Title</span><input name="title" required></label>
      <label class="field"><span>Details (optional)</span><textarea name="details" style="min-height:60px"></textarea></label>
      <label class="field"><span>Due</span><input name="dueAt" type="datetime-local" value="${local}" required></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Add assignment</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#assignment-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    addAssignment({
      subject: f.get('subject').trim(), title: f.get('title').trim(),
      details: (f.get('details') || '').trim(), dueAt: f.get('dueAt'),
    });
  };
}

function openResourceModal() {
  openModal(`<h3>Upload a resource</h3>
    <form id="resource-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Digital Electronics"></label>
      <label class="field"><span>Category</span><select name="category"><option value="notes">Notes</option><option value="pyqs">PYQs</option><option value="syllabus">Syllabus</option></select></label>
      <label class="field"><span>Title</span><input name="title" placeholder="e.g. Unit 3 notes"></label>
      <label class="field"><span>File (max 15 MB)</span><input name="file" type="file" required></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Upload</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#resource-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    uploadResource(f.get('file'), {
      subject: f.get('subject').trim(), category: f.get('category'), title: f.get('title').trim(),
    });
  };
}

function openDoubtModal() {
  if (!S.active) { toast('Join a group first.', true); return; }
  openModal(`<h3>Ask a doubt</h3>
    <form id="doubt-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Maths"></label>
      <label class="field"><span>Question</span><input name="title" required placeholder="One line question"></label>
      <label class="field"><span>Details (optional)</span><textarea name="body" style="min-height:80px"></textarea></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Post doubt</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#doubt-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    askDoubt({ subject: f.get('subject').trim(), title: f.get('title').trim(), body: (f.get('body') || '').trim() });
  };
}

function openCreateGroupModal() {
  openModal(`<h3>Create a group</h3>
    <p class="muted small" style="margin-bottom:10px">Standard name: <b>Section(MCE-2) - College (DTU) - Grad Year ('30)</b></p>
    <form id="create-group-form">
      <label class="field"><span>Section</span><input name="section" required placeholder="e.g. MCE-2"></label>
      <label class="field"><span>College</span><input name="college" required placeholder="e.g. DTU"></label>
      <label class="field"><span>Grad year</span><input name="gradYear" required maxlength="4" placeholder="e.g. 30 for '30"></label>
      <label class="field"><span>Description (optional)</span><input name="description"></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Create section</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#create-group-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    const section = (f.get('section') || '').trim().replace(/^section\s*/i, '');
    const college = (f.get('college') || '').trim().replace(/^college\s*/i, '');
    let grad = (f.get('gradYear') || '').trim().replace(/[^0-9]/g, '');
    if (grad.length === 4) grad = grad.slice(2);
    if (!section || !college || grad.length < 2) { toast('Enter section, college and grad year.'); return; }
    const fullYear = 2000 + asInt(grad);
    const year = Math.max(1, Math.min(5, 4 - (fullYear - new Date().getFullYear())));
    createGroup({
      name: `Section(${section}) - College (${college}) - Grad Year ('${grad})`,
      branch: college, year, description: (f.get('description') || '').trim(),
    });
  };
}

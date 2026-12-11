/* Padhora web — views. */

const Views = { mount: {} };

function pageHead(title, subtitle, action = '') {
  return `<div class="page-head between">
    <div><h1>${esc(title)}</h1><p>${esc(subtitle)}</p></div>
    <div class="row">${action}</div>
  </div>`;
}

function slotHtml(entry, key, options = {}) {
  const color = subjectColor(entry.subject);
  const done = isDoneToday(entry, key);
  const canDelete = !entry.is_shared && entry.owner_id === S.me.id;
  return `<div class="slot">
    <i class="bar" style="background:${color}"></i>
    <div class="grow">
      <div class="when">${fmtRange(asInt(entry.start_min), asInt(entry.end_min))}${entry.room ? ' · ' + esc(entry.room) : ''}</div>
      <div class="title">${esc(entry.subject)}</div>
      <div class="sub">${entry.topic ? esc(entry.topic) + ' · ' : ''}${entry.kind === 'study' ? 'Study block' : 'Class'}${entry.is_shared ? ' · section' : ''}</div>
    </div>
    <div class="row" style="gap:6px">
      ${options.attendance
        ? `<button class="btn small-btn soft" data-attend="${esc(entry.subject)}" data-key="${key}">Present</button>
           <button class="btn small-btn ghost" data-absent="${esc(entry.subject)}" data-key="${key}">Absent</button>`
        : `<button class="icon-btn" title="${done ? 'Mark not done' : 'Mark done'}" data-complete="${esc(entry.id)}" data-key="${key}">${done ? '✓' : '○'}</button>`}
      ${canDelete ? `<button class="icon-btn" title="Delete slot" data-del-entry="${esc(entry.id)}">🗑</button>` : ''}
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

  return `${pageHead(`Hi, ${esc((S.me.name || '').split(' ')[0])}`, now.toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' }),
    `<button class="btn small-btn" data-add-entry>+ Add slot</button>`)}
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

    <div class="section-title">Today · ${WEEK_FULL[weekdayIndex(now)]}</div>
    ${today.length ? today.map((e) => slotHtml(e, key)).join('') : `<div class="empty"><div class="big">☀</div><b>Nothing planned today</b>Add a class or study block, or check your week in Schedule.</div>`}`;
};
Views.mount.today = () => {
  $$('[data-add-entry]').forEach((b) => b.onclick = openEntryModal);
  wireSlotActions();
  $$('[data-attend]').forEach((b) => b.onclick = () => markAttendance(b.dataset.attend, b.dataset.key, 'present'));
  $$('[data-absent]').forEach((b) => b.onclick = () => markAttendance(b.dataset.absent, b.dataset.key, 'absent'));
};

function wireSlotActions() {
  $$('[data-complete]').forEach((b) => b.onclick = () => toggleComplete(b.dataset.complete, b.dataset.key));
  $$('[data-del-entry]').forEach((b) => b.onclick = () => {
    if (confirm('Delete this slot? Points from completed runs are taken back.')) deleteEntry(b.dataset.delEntry);
  });
}

/* ------------------------------------------------------------- schedule */
Views.schedule = () => {
  const grouped = WEEK.map((label, i) => ({
    label: WEEK_FULL[i],
    list: S.entries.filter((e) => asInt(e.weekday) === i + 1).sort((a, b) => asInt(a.start_min) - asInt(b.start_min)),
  }));
  return `${pageHead('Schedule', 'Your week. Section classes show for everyone.', `<button class="btn small-btn ghost" data-export-ics>Export .ics</button><button class="btn small-btn" data-add-entry>+ Add slot</button>`)}
    ${grouped.map((day) => `<div class="section-title">${day.label}</div>
      ${day.list.length
        ? day.list.map((e) => slotHtml(e, dayKeyForWeekday(e.weekday))).join('')
        : `<div class="card tight muted small">Nothing on ${day.label}.</div>`}`).join('')}`;
};
Views.mount.schedule = () => {
  $$('[data-add-entry]').forEach((b) => b.onclick = openEntryModal);
  $$('[data-export-ics]').forEach((b) => b.onclick = exportCalendar);
  wireSlotActions();
};
function dayKeyForWeekday(weekday) {
  const now = new Date();
  const diff = (asInt(weekday) - (weekdayIndex(now) + 1) + 7) % 7;
  const d = new Date(now); d.setDate(d.getDate() + diff);
  return dayKey(d);
}

/* ----------------------------------------------------------------- chat */
Views.section = () => {
  if (!S.active) {
    return `${pageHead('Section chat', 'Chat lives in a group')}
      <div class="empty"><div class="big">💬</div><b>Chat lives in a group</b>Join a group and this tab fills up.<div style="margin-top:16px"><button class="btn" data-view="groups">Find your group</button></div></div>`;
  }
  const members = S.active.member_count || groupMembers().length;
  const chips = S.groups.length > 1 ? `<div class="wrap" style="margin-bottom:12px">${S.groups.map((g) => `
    <button class="chip ${g.id === S.chatId ? 'active' : ''}" data-chat="${g.id}">${esc(g.name)}</button>`).join('')}</div>` : '';
  return `${pageHead(S.active.name, `${members} members · live chat`)}
    ${chips}
    <div class="chat-wrap">
      <div class="chat-scroll" id="chat-scroll">${chatMessagesHtml()}</div>
      <form class="chat-input" id="chat-form">
        <label class="icon-btn" title="Attach file" style="cursor:pointer">📎
          <input type="file" id="chat-file" class="hidden">
        </label>
        <input id="chat-text" class="grow" placeholder="Message ${esc(S.active.name)}…" autocomplete="off">
        <button class="icon-btn" type="submit" style="background:var(--primary);border:0;color:#fff">↑</button>
      </form>
    </div>`;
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
          ${e.created_by === S.me.id || S.active.role === 'admin' ? `<button class="icon-btn" data-del-exam="${e.id}" title="Delete exam">🗑</button>` : ''}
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
  $$('[data-add-exam]').forEach((b) => b.onclick = openExamModal);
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
  const overall = summary.length
    ? Math.round(summary.reduce((a, s) => a + s.present, 0) / summary.reduce((a, s) => a + s.total, 0) * 100) : 0;
  const todayKey = dayKey(new Date());
  const pending = S.attendance.filter((a) => a.status === 'pending');
  return `${pageHead('Attendance', 'Present, absent and your 75% warning')}
    <div class="stat-grid">
      <div class="stat"><b>${overall}%</b><span>Overall</span></div>
      <div class="stat"><b>${summary.reduce((a, s) => a + s.present, 0)}</b><span>Present</span></div>
      <div class="stat"><b>${summary.reduce((a, s) => a + s.total, 0)}</b><span>Classes logged</span></div>
      <div class="stat"><b>${summary.filter((s) => s.percent < 75).length}</b><span>Below 75%</span></div>
    </div>
    ${pending.length ? `<div class="section-title">Waiting for you</div>
      ${pending.map((a) => `<div class="list-item"><div class="ico-box" style="background:rgba(255,138,76,.15)">?</div>
        <div class="grow"><div class="title">${esc(a.subject)}</div><div class="sub">${esc(prettyDate(a.on_date))} · class ended</div></div>
        <button class="btn small-btn soft" data-att="present" data-subject="${esc(a.subject)}" data-key="${String(a.on_date).slice(0, 10)}">Present</button>
        <button class="btn small-btn ghost" data-att="absent" data-subject="${esc(a.subject)}" data-key="${String(a.on_date).slice(0, 10)}">Absent</button>
      </div>`).join('')}` : ''}
    <div class="section-title">By subject</div>
    ${summary.length ? summary.map((s) => `<div class="card tight" style="margin-bottom:8px">
      <div class="between"><b>${esc(s.subject)}</b><span class="small ${s.percent < 75 ? 'muted' : ''}" style="${s.percent < 75 ? 'color:var(--danger)' : ''}">${s.percent}%</span></div>
      <div class="progress" style="margin:8px 0 6px"><i style="width:${s.percent}%;${s.percent < 75 ? 'background:var(--danger)' : ''}"></i></div>
      <div class="tiny muted">${s.present} present of ${s.total}${neededFor75(s) ? ` · attend ${neededFor75(s)} more in a row to reach 75%` : ''}</div>
    </div>`).join('') : `<div class="empty"><div class="big">✓</div><b>No attendance yet</b>Mark today's class as present or absent.</div>`}
    <div class="section-title">Log a class</div>
    <form class="card" id="att-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Data Structures"></label>
      <label class="field"><span>Date</span><input name="date" type="date" value="${todayKey}" required></label>
      <label class="field"><span>Status</span><select name="status"><option value="present">Present</option><option value="absent">Absent</option><option value="cancelled">Cancelled</option></select></label>
      <button class="btn block" type="submit">Save</button>
    </form>`;
};
Views.mount.attendance = () => {
  $$('[data-att]').forEach((b) => b.onclick = () => markAttendance(b.dataset.subject, b.dataset.key, b.dataset.att));
  const form = $('#att-form');
  if (form) form.onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(form);
    markAttendance(f.get('subject'), f.get('date'), f.get('status'));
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
  const list = S.resources.filter((r) => S.resourceCat === 'all' || r.category === S.resourceCat);
  return `${pageHead('Resources', 'Notes, PYQs and syllabus files from your section', `<button class="btn small-btn" data-add-resource>+ Upload</button>`)}
    <div class="wrap" style="margin-bottom:14px">${cats.map(([id, label]) => `<button class="chip ${S.resourceCat === id ? 'active' : ''}" data-cat="${id}">${label}</button>`).join('')}</div>
    ${list.length ? list.map((r) => `<div class="list-item">
      <div class="ico-box" style="background:${subjectColor(r.subject)}22;color:${subjectColor(r.subject)}">▤</div>
      <div class="grow">
        <div class="title ellipsis">${esc(r.title || r.file_name)}</div>
        <div class="sub">${esc(r.subject)} · ${esc(r.category)} · ${relative(r.created_at)}</div>
      </div>
      <button class="chip ${S.upvotes.has(r.id) ? 'active' : ''}" data-upvote="${r.id}">▲ ${asInt(r.upvotes)}</button>
      <a class="btn small-btn ghost" href="${esc(safeLink(r.file_url))}" target="_blank" rel="noopener">Open</a>
    </div>`).join('') : `<div class="empty"><div class="big">▤</div><b>No files here yet</b>Upload notes or PYQs for your section.</div>`}`;
};
Views.mount.resources = () => {
  $$('[data-cat]').forEach((b) => b.onclick = () => { S.resourceCat = b.dataset.cat; render(); });
  $$('[data-upvote]').forEach((b) => b.onclick = () => {
    const r = S.resources.find((x) => x.id === b.dataset.upvote);
    if (r) toggleUpvote(r);
  });
  $$('[data-add-resource]').forEach((b) => b.onclick = openResourceModal);
};

/* ---------------------------------------------------------------- doubts */
Views.doubts = () => {
  if (!S.active) return `${pageHead('Doubts', 'Join a group to ask doubts')}${emptyNoGroup()}`;
  return `${pageHead('Doubts', 'Ask your section and accept the best answer', `<button class="btn small-btn" data-ask>+ Ask</button>`)}
    ${S.doubts.length ? S.doubts.map((d) => {
      const answers = S.answers.filter((a) => a.doubt_id === d.id);
      const author = S.people.find((p) => p.id === d.user_id) || {};
      const accepted = answers.find((a) => a.id === d.accepted_answer_id);
      return `<div class="card" style="margin-bottom:10px" data-doubt="${d.id}">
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
    }).join('') : `<div class="empty"><div class="big">?</div><b>No doubts yet</b>Ask the first question.</div>`}`;
};
Views.mount.doubts = () => {
  $$('[data-ask]').forEach((b) => b.onclick = openDoubtModal);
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
        <div class="tiny" style="color:${who.color || '#7c5cff'}">${esc(who.name || 'Student')}${isAccepted ? ' · accepted answer' : ''}</div>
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
    <div class="section-title">Focus timer</div>
    <form class="card" id="focus-form">
      <div class="between"><b>Log a focus session</b><span class="small muted">+2 points per 5 minutes</span></div>
      <div class="row" style="margin-top:10px">
        <select name="minutes" class="grow">
          <option value="25">25 minutes</option>
          <option value="50">50 minutes</option>
          <option value="5">5 minutes</option>
          <option value="15">15 minutes</option>
        </select>
        <button class="btn" type="submit">Log</button>
      </div>
    </form>
    <div class="section-title">Badges</div>
    <div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px">
      ${S.achievements.map((a) => `<div class="badge-tile ${S.myBadges.has(a.code) ? '' : 'locked'}">
        <div class="emoji">${badgeEmoji(a.icon)}</div><b>${esc(a.title)}</b><span>${esc(a.description)}</span>
      </div>`).join('') || '<div class="card muted small">Badges load when the schema is installed.</div>'}
    </div>`;
};
Views.mount.stats = () => {
  const form = $('#focus-form');
  if (form) form.onsubmit = (e) => {
    e.preventDefault();
    logFocus(asInt(new FormData(form).get('minutes')));
  };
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
      <div class="row" style="gap:6px">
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
  $$('[data-create-group]').forEach((b) => b.onclick = openCreateGroupModal);
  $$('[data-join-group]').forEach((b) => b.onclick = () => $('#join-form') && $('#join-form').scrollIntoView({ behavior: 'smooth' }));
  const form = $('#join-form');
  if (form) form.onsubmit = (e) => { e.preventDefault(); joinGroup(new FormData(form).get('code')); };
};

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
};

/* ---------------------------------------------------------------- modals */
function openEntryModal() {
  if (!S.active && !S.me.section_id) {
    toast('Join a group first, or keep a solo schedule from the Groups tab.', true);
    return;
  }
  const canShare = S.active && S.active.role === 'admin';
  openModal(`<h3>Add a slot</h3>
    <form id="entry-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. Operating Systems"></label>
      <label class="field"><span>Topic (optional)</span><input name="topic" placeholder="e.g. Deadlocks"></label>
      <label class="field"><span>Days</span>
        <div class="wrap">${WEEK.map((d, i) => `<label class="chip" style="cursor:pointer"><input type="checkbox" name="day" value="${i + 1}" style="width:auto;margin-right:4px">${d}</label>`).join('')}</div>
      </label>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Start</span><input name="start" type="time" value="09:00" required></label>
        <label class="field grow"><span>End</span><input name="end" type="time" value="10:00" required></label>
      </div>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Kind</span><select name="kind"><option value="class">Class</option><option value="study">Study block</option></select></label>
        <label class="field grow"><span>Room (optional)</span><input name="room" placeholder="e.g. B-204"></label>
      </div>
      ${canShare ? `<label class="field"><span>Share with section</span>
        <label class="chip" style="cursor:pointer"><input type="checkbox" name="shared" style="width:auto;margin-right:6px">Every member gets this class</label></label>` : ''}
      <div class="modal-actions"><button class="btn grow" type="submit">Add slot</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#entry-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    const days = f.getAll('day').map(Number);
    if (!days.length) { toast('Pick at least one day.', true); return; }
    const startMin = toMin(f.get('start')), endMin = toMin(f.get('end'));
    if (endMin <= startMin) { toast('End time must be after the start.', true); return; }
    addEntry({
      subject: f.get('subject').trim(), topic: (f.get('topic') || '').trim(), weekdays: days,
      startMin, endMin, kind: f.get('kind'), room: (f.get('room') || '').trim(),
      shared: Boolean(f.get('shared')),
    });
  };
}

function openExamModal() {
  if (!S.active) { toast('Join a group first.', true); return; }
  openModal(`<h3>Add an exam</h3>
    <form id="exam-form">
      <label class="field"><span>Subject</span><input name="subject" required placeholder="e.g. DBMS"></label>
      <label class="field"><span>Title (optional)</span><input name="title" placeholder="e.g. Mid semester"></label>
      <label class="field"><span>Date</span><input name="date" type="date" required></label>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Start</span><input name="start" type="time" value="09:00" required></label>
        <label class="field grow"><span>Duration (min)</span><input name="duration" type="number" value="120" min="15" step="15"></label>
      </div>
      <label class="field"><span>Room (optional)</span><input name="room" placeholder="e.g. Hall 2"></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Add exam</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#exam-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    addExam({
      subject: f.get('subject').trim(), title: (f.get('title') || '').trim(), date: f.get('date'),
      startMin: toMin(f.get('start')), durationMin: asInt(f.get('duration')) || 120, room: (f.get('room') || '').trim(),
    });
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
    <form id="create-group-form">
      <label class="field"><span>Group name</span><input name="name" required placeholder="e.g. CSE 3B"></label>
      <div class="row" style="gap:10px">
        <label class="field grow"><span>Branch</span><input name="branch" placeholder="CSE"></label>
        <label class="field" style="width:110px"><span>Year</span><input name="year" type="number" value="3" min="1" max="6"></label>
      </div>
      <label class="field"><span>Description (optional)</span><input name="description"></label>
      <div class="modal-actions"><button class="btn grow" type="submit">Create group</button><button class="btn ghost" type="button" data-close="1">Cancel</button></div>
    </form>`);
  $('#create-group-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    createGroup({
      name: f.get('name').trim(), branch: (f.get('branch') || '').trim(),
      year: asInt(f.get('year')) || 1, description: (f.get('description') || '').trim(),
    });
  };
}

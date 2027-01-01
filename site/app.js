/* Padhora web — core: Supabase, state, auth, loading, actions, shell. */

const SUPABASE_URL = 'https://bwllqdzalcuhadsxxjzs.supabase.co';
const SUPABASE_KEY = 'sb_publishable_BeHfjeWSQoL1zDsNg3df1A_hn8XBkRu';

const sb = supabase.createClient(SUPABASE_URL, SUPABASE_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
});

const ANDROID_MANIFEST_URL = '/version.json';
let ANDROID_RELEASE = null;

const S = {
  session: null,
  me: null,
  groups: [],
  active: null,
  entries: [],
  timetableExceptions: { skippedDates: {}, dayOverrides: {} },
  completions: [],
  exams: [],
  assignments: [],
  attendance: [],
  notifications: [],
  people: [],
  resources: [],
  upvotes: new Set(),
  doubts: [],
  answers: [],
  members: [],
  messages: [],
  achievements: [],
  myBadges: new Set(),
  examTopics: [],
  weekly: {},
  pointsByDay: {},
  view: 'today',
  chatId: null,
  loading: true,
  authTab: 'in',
  authBusy: false,
  authError: '',
  filter: new Set(),
  rankScope: 'group',
  resourceCat: 'all',
  resourceSubject: 'all',
  doubtSubject: 'all',
  doubtQuery: '',
  searchQuery: '',
  groupFilter: null,
  schedDay: null,
  attDate: null,
  weekOffset: 0,
  focusSessions: [],
  archives: [],
  focusEntryId: null,
  focus: {
    focusMin: 25,
    breakMin: 5,
    secondsLeft: 25 * 60,
    running: false,
    onBreak: false,
    focusedSec: 0,
    ticker: null,
    musicOn: true,
    musicTrack: 'calm',
    musicVolume: 0.85,
    pipWin: null,
  },
  notifChannel: null,
  chatChannel: null,
  focusLeft: 25 * 60,
  focusTimer: null,
};

const $ = (sel) => document.querySelector(sel);
const $$ = (sel) => Array.from(document.querySelectorAll(sel));

const PALETTE = ['#4c8dff', '#2bd4a4', '#f2a93b', '#f06a8a', '#6bb3ff', '#f6c453', '#9c8cff'];

function esc(value) {
  return String(value == null ? '' : value)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}
function asInt(v) { const n = parseInt(v, 10); return Number.isFinite(n) ? n : 0; }
function dayKey(d) {
  const x = d instanceof Date ? d : new Date(d);
  const p = (n) => String(n).padStart(2, '0');
  return `${x.getFullYear()}-${p(x.getMonth() + 1)}-${p(x.getDate())}`;
}
function parseDay(key) { const [y, m, d] = String(key).split('-').map(Number); return new Date(y, m - 1, d); }
function dateOnly(d) {
  const x = d instanceof Date ? d : parseDay(d);
  return new Date(x.getFullYear(), x.getMonth(), x.getDate());
}
function fmtMin(min) {
  const h = Math.floor(min / 60) % 24, m = min % 60;
  const ampm = h >= 12 ? 'PM' : 'AM';
  const hh = h % 12 === 0 ? 12 : h % 12;
  return `${hh}:${String(m).padStart(2, '0')} ${ampm}`;
}
function fmtRange(a, b) { return `${fmtMin(a)} – ${fmtMin(b)}`; }
function toMin(value) { const [h, m] = String(value || '00:00').split(':').map(Number); return (h || 0) * 60 + (m || 0); }
function toTimeValue(min) { return `${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`; }
function weekdayIndex(d) { return (d.getDay() + 6) % 7; }
const WEEK = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const WEEK_FULL = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
function prettyDay(date) {
  const d = new Date(date);
  const today = new Date();
  const diff = Math.round((parseDay(dayKey(d)) - parseDay(dayKey(today))) / 86400000);
  if (diff === 0) return 'Today';
  if (diff === 1) return 'Tomorrow';
  if (diff === -1) return 'Yesterday';
  return d.toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' });
}
function prettyDate(date) { return new Date(date).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }); }
function relative(date) {
  const diff = Math.round((Date.now() - new Date(date).getTime()) / 1000);
  if (diff < 60) return 'just now';
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  if (diff < 604800) return `${Math.floor(diff / 86400)}d ago`;
  return new Date(date).toLocaleDateString(undefined, { day: 'numeric', month: 'short' });
}
function subjectColor(name) {
  let h = 0;
  for (const ch of String(name || 'x')) h = (h * 31 + ch.charCodeAt(0)) & 0x7fffffff;
  return PALETTE[h % PALETTE.length];
}
function hexA(hex, alpha) {
  const h = String(hex || '#4c8dff').replace('#', '');
  const full = h.length === 3 ? h.split('').map((c) => c + c).join('') : h;
  const n = parseInt(full, 16) || 0;
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${alpha})`;
}
function fmtDay(d) {
  return new Date(d).toLocaleDateString(undefined, { day: 'numeric', month: 'short' });
}
function avatarHtml(name, color, size = 34) {
  const initials = String(name || '?').trim().split(/\s+/).map((p) => p[0]).slice(0, 2).join('').toUpperCase();
  return `<div class="avatar" style="width:${size}px;height:${size}px;background:${color || '#4c8dff'};font-size:${Math.round(size * 0.36)}px">${esc(initials)}</div>`;
}
function toast(message, isError = false) {
  const el = document.createElement('div');
  el.className = 'toast' + (isError ? ' err' : '');
  el.textContent = message;
  $('#toast-root').appendChild(el);
  setTimeout(() => el.remove(), 4200);
}
function errorText(error) {
  if (!error) return 'Something went wrong.';
  const msg = error.message || String(error);
  if (/Invalid login credentials/i.test(msg)) return 'Email or password is wrong.';
  if (/already registered/i.test(msg)) return 'This email is already registered. Sign in instead.';
  if (/Email not confirmed/i.test(msg)) return 'Confirm the link we emailed you, then sign in.';
  if (/row-level security|permission denied/i.test(msg)) return 'You do not have permission for that action.';
  if (/Failed to fetch|NetworkError/i.test(msg)) return 'No connection. Try again when you are online.';
  return msg.replace(/^.*?:\s*/, '');
}

/* ---------------------------------------------------------------- auth */
async function boot() {
  // Release metadata is served by the same Cloudflare site as the web app.
  // Do not block sign-in while the optional release check runs.
  loadAndroidRelease();
  sb.auth.onAuthStateChange((event, session) => {
    const wasIn = Boolean(S.session);
    S.session = session;
    if (session && !wasIn) loadAll();
    if (!session && wasIn) { resetState(); render(); }
  });
  S.session = (await sb.auth.getSession()).data.session;
  if (S.session) await loadAll(); else { S.loading = false; render(); }
}

function resetState() {
  if (S.focus.ticker) { clearInterval(S.focus.ticker); S.focus.ticker = null; }
  focusPipClose();
  focusMusicStop();
  S.focus = { focusMin: 25, breakMin: 5, secondsLeft: 25 * 60, running: false, onBreak: false, focusedSec: 0, ticker: null, musicOn: true, musicTrack: 'calm', musicVolume: 0.85, pipWin: null };
  loadFocusPrefs();
  S.me = null; S.groups = []; S.active = null; S.entries = []; S.completions = [];
  S.exams = []; S.assignments = []; S.attendance = []; S.notifications = []; S.people = [];
  S.resources = []; S.upvotes = new Set(); S.doubts = []; S.answers = []; S.members = [];
  S.messages = []; S.achievements = []; S.myBadges = new Set(); S.examTopics = [];
  S.weekly = {}; S.pointsByDay = {}; S.chatId = null; S.view = 'today'; S.filter = new Set();
  S.groupFilter = null; S.schedDay = null; S.attDate = null; S.weekOffset = 0; S.searchQuery = '';
  S.focusSessions = []; S.archives = []; S.focusEntryId = null;
  S.timetableExceptions = { skippedDates: {}, dayOverrides: {} };
  S.resourceSubject = 'all'; S.doubtSubject = 'all';
  if (S.notifChannel) { sb.removeChannel(S.notifChannel); S.notifChannel = null; }
  if (S.chatChannel) { sb.removeChannel(S.chatChannel); S.chatChannel = null; }
}

async function signIn(email, password) {
  S.authBusy = true; S.authError = ''; render();
  const { error } = await sb.auth.signInWithPassword({ email: email.trim(), password });
  S.authBusy = false;
  if (error) { S.authError = errorText(error); render(); }
}
async function signUp(name, email, password, referral) {
  S.authBusy = true; S.authError = ''; render();
  const meta = { name: name.trim() };
  if (referral.trim()) meta.referral_code = referral.trim().toUpperCase();
  const { data, error } = await sb.auth.signUp({ email: email.trim(), password, options: { data: meta } });
  S.authBusy = false;
  if (error) { S.authError = errorText(error); render(); return; }
  if (!data.session) {
    S.authError = `Almost there! Confirm the link we emailed to ${email.trim()}, then sign in.`;
    S.authTab = 'in';
    render();
    return;
  }
  await loadAll();
}
async function signOut() {
  await sb.auth.signOut();
  resetState();
  S.loading = false;
  render();
}

/* --------------------------------------------------------------- load */
async function loadAll() {
  if (!S.session) return;
  S.loading = S.me == null;
  render();
  try {
    const uid = S.session.user.id;
    let row = null;
    for (let i = 0; i < 3 && !row; i++) {
      const res = await sb.from('profiles').select('*').eq('id', uid).maybeSingle();
      row = res.data;
      if (!row) await new Promise((r) => setTimeout(r, 400));
    }
    if (!row) {
      const meta = S.session.user.user_metadata || {};
      await sb.from('profiles').upsert({
        id: uid,
        name: meta.name || (S.session.user.email || 'Student').split('@')[0],
        email: S.session.user.email,
        referral_code: 'HIVE' + uid.slice(0, 6).toUpperCase(),
      });
      row = (await sb.from('profiles').select('*').eq('id', uid).single()).data;
    }
    S.me = row;
    loadTimetableExceptions();

    const groups = await sb.rpc('my_groups');
    S.groups = Array.isArray(groups.data) ? groups.data : [];
    S.active = S.groups.find((g) => g.is_active) || S.groups[0] || null;

    await loadWorkspace();
    await refreshNotifications();
    subscribeNotifications();
  } catch (e) {
    toast(errorText(e), true);
  }
  S.loading = false;
  render();
}

function groupIds() {
  const ids = S.groups.map((g) => g.id);
  return ids.length ? ids : (S.me && S.me.section_id ? [S.me.section_id] : []);
}

async function loadWorkspace() {
  const uid = S.session.user.id;
  const ids = groupIds();

  const entryQuery = sb.from('timetable').select('*');
  const scope = ids.length
    ? `owner_id.eq.${uid},and(is_shared.eq.true,section_id.in.(${ids.join(',')}))`
    : `owner_id.eq.${uid}`;
  const [entries, completions, exams, assignments, feedback, attendance, people, weekly, events, focus, archives] = await Promise.all([
    entryQuery.or(scope).order('weekday').order('start_min'),
    sb.from('completions').select('entry_id,on_date,done').eq('user_id', uid),
    ids.length ? sb.from('exams').select('*').in('section_id', ids).order('exam_date') : Promise.resolve({ data: [] }),
    ids.length ? sb.from('assignments').select('*').in('section_id', ids).order('due_at') : Promise.resolve({ data: [] }),
    sb.from('submissions').select('assignment_id').eq('user_id', uid),
    sb.from('attendance').select('*').eq('user_id', uid).order('on_date', { ascending: false }),
    sb.from('profiles').select('*').order('points', { ascending: false }),
    sb.rpc('weekly_points'),
    sb.from('points_events').select('delta,created_at').eq('user_id', uid)
      .gte('created_at', dayKey(new Date(Date.now() - 14 * 86400000))),
    sb.from('focus_sessions').select('*').eq('user_id', uid).order('created_at', { ascending: false }).limit(500),
    sb.from('semester_archives').select('*').eq('user_id', uid).order('created_at', { ascending: false }),
  ]);
  S.focusSessions = focus.data || [];
  S.archives = archives.data || [];

  S.entries = entries.data || [];
  const done = (completions.data || []).filter((r) => r.done !== false).map((r) => `${r.entry_id}|${String(r.on_date).slice(0, 10)}`);
  S.completions = done;
  S.exams = exams.data || [];
  S.assignments = (assignments.data || []).map((a) => ({
    ...a, submitted: (feedback.data || []).some((f) => f.assignment_id === a.id),
  }));
  S.attendance = attendance.data || [];
  S.people = people.data || [];
  S.weekly = {};
  (Array.isArray(weekly.data) ? weekly.data : []).forEach((r) => { S.weekly[r.user_id] = asInt(r.points); });
  S.pointsByDay = {};
  (events.data || []).forEach((e) => {
    const key = dayKey(new Date(e.created_at));
    S.pointsByDay[key] = (S.pointsByDay[key] || 0) + asInt(e.delta);
  });

  await Promise.all([loadResources(), loadDoubts(), loadBadges(), loadExamTopics(), loadMembers()]);
  if (!S.chatId || !ids.includes(S.chatId)) S.chatId = S.active ? S.active.id : null;
  if (S.chatId) await loadMessages(S.chatId);
}

async function refreshPoints() {
  const { data } = await sb.from('profiles').select('*').eq('id', S.session.user.id).single();
  if (data) S.me = data;
}

async function refreshNotifications() {
  const { data } = await sb.from('notifications').select('*')
    .eq('user_id', S.session.user.id).order('created_at', { ascending: false }).limit(60);
  S.notifications = data || [];
  updateUnreadBadges();
}

function subscribeNotifications() {
  if (S.notifChannel) return;
  S.notifChannel = sb.channel('notif-' + S.session.user.id)
    .on('postgres_changes', {
      event: 'INSERT', schema: 'public', table: 'notifications',
      filter: `user_id=eq.${S.session.user.id}`,
    }, (payload) => {
      S.notifications.unshift(payload.new);
      updateUnreadBadges();
      toast(payload.new.title);
      if (S.view === 'notifications') render();
    })
    .subscribe();
}

function updateUnreadBadges() {
  const unread = S.notifications.filter((n) => !n.is_read).length;
  $$('[data-unread]').forEach((el) => {
    el.textContent = unread > 9 ? '9+' : String(unread);
    el.classList.toggle('hidden', unread === 0);
  });
}

async function loadResources() {
  const ids = groupIds();
  if (!ids.length) { S.resources = []; return; }
  const [res, votes] = await Promise.all([
    sb.from('resources').select('*').in('section_id', ids).order('created_at', { ascending: false }),
    sb.from('resource_upvotes').select('resource_id').eq('user_id', S.session.user.id),
  ]);
  S.resources = res.data || [];
  S.upvotes = new Set((votes.data || []).map((v) => v.resource_id));
}

async function loadDoubts() {
  const ids = groupIds();
  if (!ids.length) { S.doubts = []; S.answers = []; return; }
  const res = await sb.from('doubts').select('*').in('section_id', ids).order('created_at', { ascending: false }).limit(100);
  S.doubts = res.data || [];
  if (S.doubts.length) {
    const ans = await sb.from('doubt_answers').select('*').in('doubt_id', S.doubts.map((d) => d.id)).order('created_at');
    S.answers = ans.data || [];
  } else S.answers = [];
}

async function loadBadges() {
  const [badges, mine] = await Promise.all([
    sb.from('badges').select('*').order('sort'),
    sb.from('user_badges').select('badge_code').eq('user_id', S.session.user.id),
  ]);
  S.achievements = badges.data || [];
  S.myBadges = new Set((mine.data || []).map((b) => b.badge_code));
}

async function loadExamTopics() {
  const res = await sb.from('exam_topics').select('*').eq('user_id', S.session.user.id);
  S.examTopics = res.data || [];
}

async function loadMembers() {
  if (!S.active) { S.members = []; return; }
  const res = await sb.rpc('section_members', { p_section: S.active.id });
  S.members = Array.isArray(res.data) ? res.data : [];
}

async function loadMessages(sectionId) {
  const res = await sb.from('messages').select('*').eq('section_id', sectionId)
    .order('created_at', { ascending: false }).limit(120);
  S.messages = (res.data || []).slice().reverse();
  subscribeChat(sectionId);
}

function subscribeChat(sectionId) {
  if (S.chatChannel) { sb.removeChannel(S.chatChannel); S.chatChannel = null; }
  S.chatChannel = sb.channel('chat-' + sectionId)
    .on('postgres_changes', {
      event: 'INSERT', schema: 'public', table: 'messages',
      filter: `section_id=eq.${sectionId}`,
    }, (payload) => {
      if (S.chatId !== sectionId) return;
      S.messages.push(payload.new);
      if (S.view === 'section') renderMessagesOnly();
    })
    .subscribe();
}

/* ------------------------------------------------------------- actions */
function guard(fn) {
  return async (...args) => {
    try { await fn(...args); }
    catch (e) { toast(errorText(e), true); }
  };
}

const openChat = guard(async (id) => {
  if (S.chatId === id) return;
  S.chatId = id;
  await loadMessages(id);
  render();
});

const sendMessage = guard(async (text) => {
  const body = text.trim();
  if (!body || !S.chatId) return;
  const { error } = await sb.from('messages').insert({
    section_id: S.chatId, user_id: S.me.id, body,
  });
  if (error) throw error;
  await refreshPoints().catch(() => {});
});

const sendChatFile = guard(async (file) => {
  if (!file || !S.chatId) return;
  if (file.size > 15 * 1024 * 1024) { toast('Keep study material under 15 MB.', true); return; }
  const safe = file.name.replace(/[^A-Za-z0-9._-]/g, '_');
  const path = `${S.chatId}/${Date.now()}_${safe}`;
  const { error } = await sb.storage.from('materials').upload(path, file, { contentType: file.type || 'application/octet-stream', upsert: true });
  if (error) throw error;
  const url = sb.storage.from('materials').getPublicUrl(path).data.publicUrl;
  const box = $('#chat-text');
  const note = box ? box.value.trim() : '';
  const ins = await sb.from('messages').insert({
    section_id: S.chatId, user_id: S.me.id, body: note, file_url: url, file_name: file.name,
  });
  if (ins.error) throw ins.error;
  if (box) box.value = '';
});

const toggleComplete = guard(async (entryId, key) => {
  if (parseDay(key) > parseDay(dayKey(new Date()))) {
    toast('You can mark this done on its day or later.', true);
    return;
  }
  const marker = `${entryId}|${key}`;
  const isDone = S.completions.includes(marker);
  if (isDone) {
    await sb.from('completions').update({ done: false }).eq('user_id', S.me.id).eq('entry_id', entryId).eq('on_date', key);
    S.completions = S.completions.filter((m) => m !== marker);
  } else {
    const { error } = await sb.from('completions').upsert({
      user_id: S.me.id, entry_id: entryId, on_date: key, done: true,
    }, { onConflict: 'user_id,entry_id,on_date' });
    if (error) throw error;
    S.completions.push(marker);
  }
  await Promise.all([refreshPoints(), loadBadges()]);
  render();
});

const addEntry = guard(async (data) => {
  const shared = data.shared && S.me.section_id;
  const startDay = dateOnly(data.startDate || new Date());
  const startWeekday = weekdayIndex(startDay) + 1;
  // Only classes repeat weekly. Study blocks run every day from the start date.
  const weekdays = data.kind === 'study' ? [startWeekday] : data.weekdays;
  const rows = weekdays.map((day) => ({
    owner_id: shared ? null : S.me.id,
    section_id: S.me.section_id,
    subject: data.subject, topic: data.topic, weekday: day,
    start_min: data.startMin, end_min: data.endMin, kind: data.kind,
    room: data.room, is_shared: shared,
    is_repeating: data.kind === 'class' ? Boolean(data.repeating) : false,
    start_date: dayKey(startDay),
    end_date: data.endDate ? dayKey(dateOnly(data.endDate)) : null,
  }));
  let { error } = await sb.from('timetable').insert(rows);
  if (error && /start_date|end_date|is_repeating/i.test(error.message || '')) {
    const stripped = rows.map((r) => { const c = { ...r }; delete c.start_date; delete c.end_date; return c; });
    ({ error } = await sb.from('timetable').insert(stripped));
  }
  if (error) throw error;
  await reloadEntries();
  closeModal();
  toast('Added to your timetable.');
  render();
});

const updateEntry = guard(async (id, data) => {
  const row = {
    subject: data.subject, topic: data.topic, weekday: data.weekday,
    start_min: data.startMin, end_min: data.endMin, kind: data.kind, room: data.room,
    is_repeating: data.kind === 'class' ? Boolean(data.repeating) : false,
  };
  if (data.startDate) {
    row.start_date = dayKey(dateOnly(data.startDate));
    row.end_date = data.endDate ? dayKey(dateOnly(data.endDate)) : null;
  }
  let { error } = await sb.from('timetable').update(row).eq('id', id);
  if (error && /start_date|end_date|is_repeating/i.test(error.message || '')) {
    const stripped = { ...row }; delete stripped.start_date; delete stripped.end_date;
    ({ error } = await sb.from('timetable').update(stripped).eq('id', id));
  }
  if (error) throw error;
  // Editing all days clears per-day exceptions for this series.
  clearEntryExceptions(id);
  saveTimetableExceptions();
  await reloadEntries();
  closeModal();
  toast('Slot updated.');
  render();
});

/// Edits one day of a repeating slot without touching the other days.
const updateEntryOccurrence = guard(async (entry, key, data) => {
  S.timetableExceptions.dayOverrides[`${entry.id}|${key}`] = {
    ...entry,
    subject: data.subject, topic: data.topic,
    weekday: weekdayIndex(parseDay(key)) + 1,
    start_min: data.startMin, end_min: data.endMin,
    kind: data.kind, room: data.room,
  };
  const skipped = S.timetableExceptions.skippedDates[entry.id];
  if (Array.isArray(skipped)) {
    S.timetableExceptions.skippedDates[entry.id] = skipped.filter((d) => d !== key);
  }
  saveTimetableExceptions();
  closeModal();
  toast('Updated for this day only.');
  render();
});

const deleteEntry = guard(async (id) => {
  const { error } = await sb.from('timetable').delete().eq('id', id);
  if (error) throw error;
  S.entries = S.entries.filter((e) => e.id !== id);
  clearEntryExceptions(id);
  saveTimetableExceptions();
  closeModal();
  toast('Slot removed.');
  render();
});

/// Removes one day of a repeating slot only.
const deleteEntryOccurrence = guard(async (entry, key) => {
  const list = S.timetableExceptions.skippedDates[entry.id] || [];
  if (!list.includes(key)) list.push(key);
  S.timetableExceptions.skippedDates[entry.id] = list;
  delete S.timetableExceptions.dayOverrides[`${entry.id}|${key}`];
  saveTimetableExceptions();
  closeModal();
  toast('Removed for this day only.');
  render();
});

const updateExam = guard(async (id, data) => {
  const { error } = await sb.from('exams').update({
    subject: data.subject, title: data.title, exam_date: data.date,
    start_time: toTimeValue(data.startMin) + ':00', duration_min: data.durationMin,
    room: data.room,
  }).eq('id', id);
  if (error) throw error;
  S.exams = (await sb.from('exams').select('*').in('section_id', groupIds()).order('exam_date')).data || [];
  closeModal();
  toast('Exam updated.');
  render();
});

const addExam = guard(async (data) => {
  const { error } = await sb.from('exams').insert({
    section_id: S.active.id, subject: data.subject, title: data.title,
    exam_date: data.date, start_time: toTimeValue(data.startMin) + ':00',
    duration_min: data.durationMin, room: data.room, created_by: S.me.id,
  });
  if (error) throw error;
  S.exams = (await sb.from('exams').select('*').in('section_id', groupIds()).order('exam_date')).data || [];
  closeModal();
  render();
});

const deleteExam = guard(async (id) => {
  const { error } = await sb.from('exams').delete().eq('id', id);
  if (error) throw error;
  S.exams = S.exams.filter((e) => e.id !== id);
  toast('Exam removed.');
  render();
});

const addAssignment = guard(async (data) => {
  const { error } = await sb.from('assignments').insert({
    section_id: S.active.id, subject: data.subject, title: data.title,
    details: data.details, due_at: new Date(data.dueAt).toISOString(), created_by: S.me.id,
  });
  if (error) throw error;
  S.assignments = (await sb.from('assignments').select('*').in('section_id', groupIds()).order('due_at')).data || [];
  closeModal();
  render();
});

const submitAssignment = guard(async (assignment) => {
  const { error } = await sb.from('submissions').upsert({
    assignment_id: assignment.id, user_id: S.me.id,
  }, { onConflict: 'assignment_id,user_id' });
  if (error) throw error;
  assignment.submitted = true;
  await refreshPoints();
  toast('Assignment marked as submitted.');
  render();
});

const markAttendance = guard(async (subject, key, status) => {
  const { error } = await sb.from('attendance').upsert({
    user_id: S.me.id, subject, on_date: key, status,
  }, { onConflict: 'user_id,subject,on_date' });
  if (error) throw error;
  S.attendance = (await sb.from('attendance').select('*').eq('user_id', S.me.id).order('on_date', { ascending: false })).data || [];
  await refreshPoints();
  const h = attendanceHours({ subject, on_date: key });
  toast(status === 'present' ? `Attendance marked present for ${fmtHrs(h)}. +5 points.` : `Attendance updated for ${fmtHrs(h)}.`);
  render();
});

const uploadResource = guard(async (file, data) => {
  if (!file) throw new Error('Choose a file first.');
  if (file.size > 15 * 1024 * 1024) throw new Error('Keep study material under 15 MB.');
  const safe = file.name.replace(/[^A-Za-z0-9._-]/g, '_');
  const path = `resources/${S.active.id}/${Date.now()}_${safe}`;
  const up = await sb.storage.from('materials').upload(path, file, { contentType: file.type || 'application/octet-stream', upsert: true });
  if (up.error) throw up.error;
  const url = sb.storage.from('materials').getPublicUrl(path).data.publicUrl;
  const { error } = await sb.from('resources').insert({
    section_id: S.active.id, uploaded_by: S.me.id, subject: data.subject,
    category: data.category, title: data.title, file_path: path,
    file_name: file.name, file_url: url,
  });
  if (error) throw error;
  await loadResources();
  closeModal();
  toast('Resource shared with your section.');
  render();
});

const toggleUpvote = guard(async (resource) => {
  if (S.upvotes.has(resource.id)) {
    await sb.from('resource_upvotes').delete().eq('resource_id', resource.id).eq('user_id', S.me.id);
    S.upvotes.delete(resource.id);
    resource.upvotes = Math.max(0, asInt(resource.upvotes) - 1);
  } else {
    const { error } = await sb.from('resource_upvotes').insert({ resource_id: resource.id, user_id: S.me.id });
    if (error) throw error;
    S.upvotes.add(resource.id);
    resource.upvotes = asInt(resource.upvotes) + 1;
  }
  render();
});

const askDoubt = guard(async (data) => {
  const { error } = await sb.from('doubts').insert({
    section_id: S.active.id, user_id: S.me.id, subject: data.subject,
    title: data.title, body: data.body,
  });
  if (error) throw error;
  await loadDoubts();
  closeModal();
  toast('Doubt posted.');
  render();
});

const answerDoubt = guard(async (doubtId, body) => {
  if (!body.trim()) return;
  const { error } = await sb.from('doubt_answers').insert({ doubt_id: doubtId, user_id: S.me.id, body: body.trim() });
  if (error) throw error;
  await loadDoubts();
  render();
  openDoubt(doubtId);
});

const acceptAnswer = guard(async (doubtId, answerId) => {
  const { error } = await sb.rpc('accept_doubt_answer', { p_doubt: doubtId, p_answer: answerId });
  if (error) throw error;
  await loadDoubts();
  render();
  openDoubt(doubtId);
});

const addExamTopics = guard(async (examId, text) => {
  const titles = text.split('\n').map((t) => t.trim()).filter(Boolean);
  if (!titles.length) return;
  const { error } = await sb.from('exam_topics').insert(titles.map((t) => ({ exam_id: examId, user_id: S.me.id, title: t })));
  if (error) throw error;
  await loadExamTopics();
  toast(`${titles.length} topics added.`);
  render();
});

const generateRevisionPlan = guard(async (examId) => {
  const exam = S.exams.find((e) => e.id === examId);
  if (!exam) return;
  const pending = S.examTopics.filter((t) => t.exam_id === examId && !t.done);
  if (!pending.length) { toast('Add some unfinished topics first.', true); return; }
  const slots = planRevision(pending.map((t) => t.title), parseDay(exam.exam_date), S.entries);
  if (!slots.length) { toast('No free window before this exam. Free a slot and try again.', true); return; }
  const rows = slots.map((s) => ({
    owner_id: S.me.id, section_id: S.me.section_id, subject: exam.subject,
    topic: s.topic, weekday: s.weekday, start_min: s.startMin, end_min: s.endMin,
    kind: 'study', room: '', is_shared: false, is_repeating: false,
    start_date: s.dateKey, end_date: s.dateKey,
  }));
  let insertedRes = await sb.from('timetable').insert(rows).select();
  if (insertedRes.error && /start_date|end_date|is_repeating/i.test(insertedRes.error.message || '')) {
    const stripped = rows.map((r) => { const c = { ...r }; delete c.start_date; delete c.end_date; return c; });
    insertedRes = await sb.from('timetable').insert(stripped).select();
  }
  const { data: inserted, error } = insertedRes;
  if (error) throw error;
  for (let i = 0; i < (inserted || []).length && i < pending.length; i++) {
    await sb.from('exam_topics').update({ scheduled_entry_id: inserted[i].id }).eq('id', pending[i].id);
  }
  await reloadEntries();
  await loadExamTopics();
  closeModal();
  toast(`${slots.length} study block${slots.length === 1 ? '' : 's'} added before the exam.`);
  render();
});

async function reloadEntries() {
  const ids = groupIds();
  const scope = ids.length
    ? `owner_id.eq.${S.me.id},and(is_shared.eq.true,section_id.in.(${ids.join(',')}))`
    : `owner_id.eq.${S.me.id}`;
  const { data } = await sb.from('timetable').select('*').or(scope).order('weekday').order('start_min');
  S.entries = data || [];
}

/* --------------------------------------------------------- reminders */
const REMINDER_KEY = 'padhora_reminders';
const FIRED_KEY = 'padhora_fired_reminders';

function remindersOn() {
  return 'Notification' in window && Notification.permission === 'granted' && localStorage.getItem(REMINDER_KEY) === '1';
}

async function setReminders(on) {
  if (!on) {
    localStorage.setItem(REMINDER_KEY, '0');
    toast('Browser reminders off.');
    render();
    return;
  }
  if (!('Notification' in window)) {
    toast('This browser cannot show reminders.', true);
    return;
  }
  const permission = await Notification.requestPermission();
  if (permission !== 'granted') {
    toast('Allow notifications for this site in your browser settings.', true);
    return;
  }
  localStorage.setItem(REMINDER_KEY, '1');
  toast('Reminders on for this browser. Keep this tab open.');
  checkReminders();
  render();
}

function testReminder() {
  if (!remindersOn()) { toast('Turn reminders on first.', true); return; }
  try {
    new Notification('Padhora reminders are on', { body: 'Classes ring 30 minutes before and at the start. Study blocks ring at the start.', icon: 'logo.png' });
  } catch (e) { toast(errorText(e), true); }
}

function firedKeys() {
  try { return new Set(JSON.parse(localStorage.getItem(FIRED_KEY) || '[]')); }
  catch (_) { return new Set(); }
}

function checkReminders() {
  if (!remindersOn() || !S.me) return;
  const now = new Date();
  const key = dayKey(now);
  const nowMin = now.getHours() * 60 + now.getMinutes() + now.getSeconds() / 60;
  const fired = firedKeys();
  for (const entry of entriesOnDate(S.entries, now)) {
    const start = asInt(entry.start_min);
    const triggers = entry.kind === 'class'
      ? [[start - 30, 'in 30 minutes'], [start, 'starting now']]
      : [[start, 'starting now']];
    for (const [at, label] of triggers) {
      if (at < 0) continue;
      const late = nowMin - at;
      if (late < 0 || late > 4) continue;
      const id = `${entry.id}|${key}|${at}`;
      if (fired.has(id)) continue;
      fired.add(id);
      try {
        new Notification(`${entry.subject} ${label}`, {
          body: `${entry.topic || (entry.kind === 'study' ? 'Study block' : 'Class')}${entry.room ? ' · ' + entry.room : ''} · ${fmtMin(start)}`,
          icon: 'logo.png', tag: id,
        });
      } catch (_) {}
    }
  }
  const list = Array.from(fired).slice(-300);
  localStorage.setItem(FIRED_KEY, JSON.stringify(list));
}

setInterval(checkReminders, 30000);

/* ---------------------------------------------------- calendar export */
function icsUtc(date) {
  const d = new Date(date);
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getUTCFullYear()}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}T${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())}Z`;
}
function icsEscape(value) {
  return String(value || '').replace(/\\/g, '\\\\').replace(/;/g, '\\;').replace(/,/g, '\\,').replace(/\n/g, '\\n');
}
function icsFold(line) {
  const out = [];
  let rest = line;
  while (rest.length > 73) { out.push(rest.slice(0, 73)); rest = ' ' + rest.slice(73); }
  out.push(rest);
  return out;
}
function startOfWeek(date) {
  const d = new Date(date);
  d.setHours(0, 0, 0, 0);
  d.setDate(d.getDate() - weekdayIndex(d));
  return d;
}
function buildIcs() {
  const stamp = icsUtc(new Date());
  const weekStart = startOfWeek(new Date());
  const days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  const lines = [
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Padhora//Study planner//EN',
    'CALSCALE:GREGORIAN', 'METHOD:PUBLISH', 'X-WR-CALNAME:Padhora timetable',
  ];
  for (const e of S.entries) {
    const startDay = entryStartsOn(e);
    const day = startDay || new Date(weekStart.getFullYear(), weekStart.getMonth(), weekStart.getDate() + (asInt(e.weekday) - 1));
    const start = new Date(day.getFullYear(), day.getMonth(), day.getDate(), Math.floor(asInt(e.start_min) / 60), asInt(e.start_min) % 60);
    const end = new Date(day.getFullYear(), day.getMonth(), day.getDate(), Math.floor(asInt(e.end_min) / 60), asInt(e.end_min) % 60);
    const rule = e.kind === 'study'
      ? 'FREQ=DAILY'
      : e.is_repeating !== false ? `FREQ=WEEKLY;BYDAY=${days[Math.min(6, Math.max(0, asInt(e.weekday) - 1))]}` : '';
    lines.push('BEGIN:VEVENT', `UID:slot-${e.id}@padhora`, `DTSTAMP:${stamp}`,
      `DTSTART:${icsUtc(start)}`, `DTEND:${icsUtc(end)}`,
      `SUMMARY:${icsEscape(e.subject + (e.topic ? ' · ' + e.topic : ''))}`,
      `DESCRIPTION:${icsEscape((e.kind === 'study' ? 'Daily study block' : 'Class') + ' planned in Padhora')}`);
    if (e.room) lines.push(`LOCATION:${icsEscape(e.room)}`);
    if (rule) lines.push(`RRULE:${rule}`);
    lines.push('END:VEVENT');
  }
  for (const exam of S.exams) {
    const [h, m] = String(exam.start_time || '09:00').split(':').map(Number);
    const start = parseDay(exam.exam_date);
    start.setHours(h || 0, m || 0, 0, 0);
    const end = new Date(start.getTime() + (asInt(exam.duration_min) || 120) * 60000);
    lines.push('BEGIN:VEVENT', `UID:exam-${exam.id}@padhora`, `DTSTAMP:${stamp}`,
      `DTSTART:${icsUtc(start)}`, `DTEND:${icsUtc(end)}`,
      `SUMMARY:${icsEscape('Exam · ' + exam.subject + (exam.title ? ' · ' + exam.title : ''))}`,
      `DESCRIPTION:${icsEscape('Exam added in Padhora')}`);
    if (exam.room) lines.push(`LOCATION:${icsEscape(exam.room)}`);
    lines.push('END:VEVENT');
  }
  lines.push('END:VCALENDAR', '');
  return lines.flatMap(icsFold).join('\r\n');
}

function exportCalendar() {
  try {
    const blob = new Blob([buildIcs()], { type: 'text/calendar;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'padhora.ics';
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
    toast('Calendar file downloaded.');
  } catch (e) {
    toast(errorText(e), true);
  }
}

/* --------------------------------------------------- revision planner */
/// Spreads topics over free study windows from tomorrow until the exam.
function planRevision(topics, examDate, entries, sessionMinutes = 45, dayStartMin = 540, dayEndMin = 1320, maxSessionsPerDay = 2) {
  const pending = topics.map((t) => String(t || '').trim()).filter(Boolean);
  if (!pending.length) return [];
  const today = new Date();
  const start = new Date(today.getFullYear(), today.getMonth(), today.getDate());
  start.setDate(start.getDate() + 1);
  const end = new Date(examDate.getFullYear(), examDate.getMonth(), examDate.getDate());
  const slots = [];
  let topicIndex = 0;
  for (let day = new Date(start); day <= end; day.setDate(day.getDate() + 1)) {
    if (topicIndex >= pending.length) break;
    if (day.getTime() === end.getTime()) break; // never on exam day
    const weekday = weekdayIndex(day) + 1;
    const dayEntries = entries.filter((e) => entryOccursOn(e, day))
      .sort((a, b) => asInt(a.start_min) - asInt(b.start_min));
    let cursor = dayStartMin;
    let placed = 0;
    for (const entry of dayEntries) {
      if (placed >= maxSessionsPerDay) break;
      while (cursor + sessionMinutes <= asInt(entry.start_min) && placed < maxSessionsPerDay) {
        if (topicIndex >= pending.length) break;
        slots.push({ weekday, dateKey: dayKey(day), startMin: cursor, endMin: cursor + sessionMinutes, topic: pending[topicIndex++] });
        cursor += sessionMinutes + 15;
        placed++;
      }
      cursor = Math.max(cursor, asInt(entry.end_min));
    }
    while (cursor + sessionMinutes <= dayEndMin && placed < maxSessionsPerDay && topicIndex < pending.length) {
      slots.push({ weekday, dateKey: dayKey(day), startMin: cursor, endMin: cursor + sessionMinutes, topic: pending[topicIndex++] });
      cursor += sessionMinutes + 15;
      placed++;
    }
  }
  return slots;
}

const toggleExamTopic = guard(async (topic) => {
  await sb.from('exam_topics').update({ done: !topic.done }).eq('id', topic.id);
  await loadExamTopics();
  render();
});

const switchGroup = guard(async (id) => {
  const { error } = await sb.rpc('switch_section', { p_section: id });
  if (error) throw error;
  toast('Group switched.');
  await loadAll();
});

const createGroup = guard(async (data) => {
  const { data: code, error } = await sb.rpc('create_section', {
    p_name: data.name, p_branch: data.branch, p_year: data.year, p_description: data.description,
  });
  if (error) throw error;
  closeModal();
  toast(`Group created. Invite code: ${code}`);
  await loadAll();
});

const joinGroup = guard(async (code) => {
  const { data: name, error } = await sb.rpc('join_section', { p_code: code });
  if (error) throw error;
  closeModal();
  toast(`Joined ${name}.`);
  await loadAll();
});

const leaveGroup = guard(async (id) => {
  const { error } = await sb.rpc('leave_section', { p_section: id });
  if (error) throw error;
  toast('You left the group.');
  await loadAll();
});

const markNotificationsRead = guard(async () => {
  const unread = S.notifications.filter((n) => !n.is_read);
  if (!unread.length) return;
  S.notifications.forEach((n) => { n.is_read = true; });
  updateUnreadBadges();
  await sb.from('notifications').update({ is_read: true }).eq('user_id', S.me.id).in('id', unread.map((n) => n.id));
});

const saveName = guard(async (name) => {
  const { error } = await sb.from('profiles').update({ name: name.trim() }).eq('id', S.me.id);
  if (error) throw error;
  S.me.name = name.trim();
  closeModal();
  toast('Name saved.');
  render();
});

const archiveSemester = guard(async (label) => {
  const { error } = await sb.rpc('archive_semester', { p_label: label || 'Semester' });
  if (error) throw error;
  closeModal();
  toast('Semester archived.');
  await loadAll();
});

const logFocus = guard(async (minutes, subject) => {
  if (minutes < 5) return;
  const row = {
    user_id: S.me.id, subject: subject || 'Focus session', on_date: dayKey(new Date()), minutes,
  };
  const { error } = await sb.from('focus_sessions').insert(row);
  if (error) throw error;
  S.focusSessions.unshift({ ...row, created_at: new Date().toISOString() });
  await refreshPoints();
  toast(`Saved ${minutes} focused minutes.`);
  render();
});

/* ------------------------------------------------------- focus timer */
const FOCUS_TRACKS = { calm: 'Calm piano', lofi: 'Lofi beats', rain: 'Soft rain' };
let focusAudio = null;
function loadFocusPrefs() {
  try {
    const p = JSON.parse(localStorage.getItem('padhora_focus') || '{}');
    if (p.musicOn != null) S.focus.musicOn = Boolean(p.musicOn);
    if (p.musicTrack && FOCUS_TRACKS[p.musicTrack]) S.focus.musicTrack = p.musicTrack;
    if (p.musicVolume != null) S.focus.musicVolume = Math.max(0, Math.min(1, Number(p.musicVolume)));
  } catch (_) {}
}
function saveFocusPrefs() {
  try {
    localStorage.setItem('padhora_focus', JSON.stringify({
      musicOn: S.focus.musicOn, musicTrack: S.focus.musicTrack, musicVolume: S.focus.musicVolume,
    }));
  } catch (_) {}
}
function focusMusicStop() {
  if (focusAudio && !focusAudio.paused) focusAudio.pause();
}
function focusMusicSync() {
  const f = S.focus;
  if (!focusAudio) {
    focusAudio = new Audio();
    focusAudio.loop = true;
    focusAudio.preload = 'auto';
  }
  const wanted = `audio/${f.musicTrack}.mp3`;
  const trackChanged = focusAudio.dataset.track !== f.musicTrack;
  if (trackChanged) {
    focusAudio.src = wanted;
    focusAudio.dataset.track = f.musicTrack;
  }
  focusAudio.volume = Math.max(0, Math.min(1, Number(f.musicVolume)));
  const shouldPlay = f.musicOn && f.running && !f.onBreak;
  if (shouldPlay) {
    if (focusAudio.paused || trackChanged) {
      const p = focusAudio.play();
      if (p && p.catch) p.catch(() => toast('Could not play the focus music. Check your browser audio permission.', true));
    }
  } else if (!focusAudio.paused) {
    focusAudio.pause();
  }
}
function fmtClock(sec) {
  const s = Math.max(0, asInt(sec));
  const m = Math.floor(s / 60), r = s % 60;
  return `${String(m).padStart(2, '0')}:${String(r).padStart(2, '0')}`;
}
function focusStart() {
  if (S.focus.running) return;
  S.focus.running = true;
  S.focus.ticker = setInterval(focusTick, 1000);
  focusMusicSync();
  focusPaint();
}
function focusPause() {
  S.focus.running = false;
  if (S.focus.ticker) { clearInterval(S.focus.ticker); S.focus.ticker = null; }
  focusMusicSync();
  focusPaint();
}
function focusReset() {
  focusPause();
  focusPipClose();
  S.focus.onBreak = false;
  S.focus.focusedSec = 0;
  S.focus.secondsLeft = S.focus.focusMin * 60;
  render();
}
function focusSet(focusMin, breakMin) {
  focusPause();
  S.focus.focusMin = Math.max(1, asInt(focusMin) || 25);
  S.focus.breakMin = Math.max(0, breakMin == null ? 5 : asInt(breakMin));
  S.focus.onBreak = false;
  S.focus.focusedSec = 0;
  S.focus.secondsLeft = S.focus.focusMin * 60;
  render();
}
function focusTick() {
  const f = S.focus;
  if (!f.running) return;
  f.secondsLeft -= 1;
  if (!f.onBreak) f.focusedSec += 1;
  if (f.secondsLeft <= 0) {
    if (f.onBreak) {
      f.onBreak = false;
      f.secondsLeft = f.focusMin * 60;
      toast('Break over. Back to focus.');
    } else if (f.breakMin > 0) {
      f.onBreak = true;
      f.secondsLeft = f.breakMin * 60;
      toast('Focus block done. Take a break.');
    } else {
      focusPause();
      f.secondsLeft = f.focusMin * 60;
    }
    focusMusicSync();
  }
  focusPaint();
}
function focusPaint() {
  focusPipPaint();
  if (S.view !== 'focus') return;
  const clock = $('#focus-clock');
  if (clock) clock.textContent = fmtClock(S.focus.secondsLeft);
  const total = (S.focus.onBreak ? S.focus.breakMin : S.focus.focusMin) * 60;
  const bar = $('#focus-bar');
  if (bar && total > 0) {
    bar.style.width = `${Math.max(0, Math.min(100, ((total - S.focus.secondsLeft) / total) * 100))}%`;
  }
  const mins = $('#focus-mins');
  if (mins) mins.textContent = `${Math.floor(S.focus.focusedSec / 60)} min focused`;
  const phase = $('#focus-phase');
  if (phase) phase.textContent = S.focus.onBreak ? 'Break' : (S.focus.running ? 'Focusing' : 'Ready');
}
const saveFocusSession = guard(async () => {
  const minutes = Math.floor(S.focus.focusedSec / 60);
  if (minutes < 5) { toast('Focus for at least 5 minutes to save a session.', true); return; }
  let subject = 'Focus session';
  if (S.focusEntryId) {
    const entry = S.entries.find((e) => e.id === S.focusEntryId);
    if (entry) subject = entry.subject;
  }
  focusPause();
  focusPipClose();
  S.focus.focusedSec = 0;
  S.focus.onBreak = false;
  S.focus.secondsLeft = S.focus.focusMin * 60;
  S.focusEntryId = null;
  await logFocus(minutes, subject);
});

/* ------------------------------------------- focus timer picture-in-picture */
function focusPipSupported() {
  return typeof window !== 'undefined' && 'documentPictureInPicture' in window;
}
function focusPipPhase() {
  return S.focus.onBreak ? 'Break' : (S.focus.running ? 'Focusing' : 'Paused');
}
function focusPipPaint() {
  const win = S.focus.pipWin;
  if (!win || win.closed) return;
  const doc = win.document;
  const clock = doc.getElementById('pip-clock');
  if (clock) clock.textContent = fmtClock(S.focus.secondsLeft);
  const total = (S.focus.onBreak ? S.focus.breakMin : S.focus.focusMin) * 60;
  const bar = doc.getElementById('pip-bar');
  if (bar && total > 0) {
    bar.style.width = `${Math.max(0, Math.min(100, ((total - S.focus.secondsLeft) / total) * 100))}%`;
  }
  const phase = doc.getElementById('pip-phase');
  if (phase) phase.textContent = focusPipPhase();
  const toggle = doc.getElementById('pip-toggle');
  if (toggle) toggle.textContent = S.focus.running ? 'Pause' : 'Resume';
  doc.documentElement.dataset.break = S.focus.onBreak ? '1' : '0';
  const pipRoot = doc.getElementById('pip-root');
  if (pipRoot) pipRoot.dataset.break = S.focus.onBreak ? '1' : '0';
}
function focusPipRender() {
  const win = S.focus.pipWin;
  if (!win || win.closed) return;
  const doc = win.document;
  const entry = S.focusEntryId ? S.entries.find((e) => e.id === S.focusEntryId) : null;
  const root = doc.getElementById('pip-root');
  if (!root) return;
  root.innerHTML = `
    <div class="pip-subject">${esc(entry ? entry.subject : 'Focus timer')}</div>
    <div class="pip-phase" id="pip-phase">${esc(focusPipPhase())}</div>
    <div class="pip-clock" id="pip-clock">${fmtClock(S.focus.secondsLeft)}</div>
    <div class="pip-bar"><i id="pip-bar"></i></div>
    <button class="pip-btn" id="pip-toggle">${S.focus.running ? 'Pause' : 'Resume'}</button>`;
  const toggle = doc.getElementById('pip-toggle');
  if (toggle) toggle.onclick = () => {
    if (S.focus.running) focusPause(); else focusStart();
    focusPipPaint();
  };
  focusPipPaint();
}
async function focusPipOpen() {
  if (!focusPipSupported()) {
    toast('The floating timer needs Chrome or Edge on desktop.', true);
    return;
  }
  if (S.focus.pipWin && !S.focus.pipWin.closed) return;
  try {
    const win = await window.documentPictureInPicture.requestWindow({ width: 360, height: 250 });
    S.focus.pipWin = win;
    const doc = win.document;
    doc.title = 'Padhora · Focus';
    doc.documentElement.style.colorScheme = 'dark';
    // Reuse the exact stylesheet loaded by the app. A relative "styles.css"
    // incorrectly resolves to /app/styles.css on the /app/ route.
    document.querySelectorAll('link[rel="stylesheet"]').forEach((source) => {
      const link = doc.createElement('link');
      link.rel = 'stylesheet';
      link.href = source.href;
      doc.head.appendChild(link);
    });
    doc.body.style.margin = '0';
    doc.body.style.minHeight = '100vh';
    doc.body.style.fontFamily = getComputedStyle(document.body).fontFamily || 'system-ui, sans-serif';
    doc.body.style.background = '#080d17';
    doc.body.style.color = '#f4f7ff';
    doc.body.innerHTML = `<main id="pip-root" class="pip-wrap"></main>`;
    win.addEventListener('pagehide', () => {
      if (S.focus.pipWin === win) S.focus.pipWin = null;
      if (S.view === 'focus') render();
    });
    focusPipRender();
    if (S.view === 'focus') render();
  } catch (err) {
    toast('Could not open the floating timer. Click a button on the page and try again.', true);
  }
}
function focusPipClose() {
  const win = S.focus && S.focus.pipWin;
  if (win && !win.closed) win.close();
  if (S.focus) S.focus.pipWin = null;
}
if (typeof window !== 'undefined') {
  window.addEventListener('pagehide', focusPipClose);
}

loadFocusPrefs();

/* ------------------------------------------------------ group admin */
const regenerateInviteCode = guard(async (sectionId) => {
  const { error } = await sb.rpc('regenerate_invite_code', { p_section: asInt(sectionId) });
  if (error) throw error;
  toast('New invite code ready.');
  await loadAll();
});
const setMemberRole = guard(async (userId, role) => {
  const { error } = await sb.rpc('set_member_role', {
    p_section: S.active.id, p_user: userId, p_role: role,
  });
  if (error) throw error;
  await loadMembers();
  toast(role === 'admin' ? 'Promoted to admin.' : 'Changed to student.');
  render();
  openMembersModal();
});
const removeMember = guard(async (userId) => {
  const { error } = await sb.rpc('remove_section_member', { p_section: S.active.id, p_user: userId });
  if (error) throw error;
  await loadMembers();
  toast('Member removed.');
  render();
  openMembersModal();
});
const transferOwnership = guard(async (userId) => {
  const { error } = await sb.rpc('transfer_section_ownership', { p_section: S.active.id, p_user: userId });
  if (error) throw error;
  toast('Ownership transferred.');
  await loadAll();
});

/* ---------------------------------------------------------------- modal */
function openModal(html) {
  $('#modal-root').innerHTML = `<div class="modal-back" data-close="1"><div class="modal" data-modal="1">${html}</div></div>`;
  document.body.style.overflow = 'hidden';
}
function closeModal() {
  $('#modal-root').innerHTML = '';
  document.body.style.overflow = '';
}
document.addEventListener('click', (e) => {
  if (e.target.dataset && e.target.dataset.close) closeModal();
});
document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') closeModal();
});

/* ---------------------------------------------------------------- shell */
const NAV = [
  ['today', '⌂', 'Today'],
  ['schedule', '▦', 'Schedule'],
  ['section', '✦', 'Section'],
  ['exams', '◈', 'Exams'],
  ['assignments', '✎', 'Assignments'],
  ['attendance', '✓', 'Attendance'],
  ['resources', '▤', 'Resources'],
  ['doubts', '?', 'Doubts'],
  ['rank', '♛', 'Rank'],
  ['stats', '◔', 'Stats'],
  ['focus', '◷', 'Focus'],
  ['search', '⌕', 'Search'],
  ['notifications', '◉', 'Alerts'],
  ['groups', '◍', 'Groups'],
  ['settings', '⚙', 'Settings'],
];

function render() {
  if (S.loading) {
    $('#app').innerHTML = `<div style="min-height:100vh;display:flex;align-items:center;justify-content:center;flex-direction:column;gap:18px">
      <img src="/logo.png" alt="Padhora" style="width:84px;height:84px;border-radius:24px;box-shadow:0 18px 60px rgba(124,92,255,.5)">
      <div style="font-weight:800;font-size:20px">Padhora</div>
      <div class="muted small">Loading your hive…</div></div>`;
    return;
  }
  if (!S.session || !S.me) { renderAuth(); return; }
  renderShell();
}

function renderAuth() {
  const tab = S.authTab;
  $('#app').innerHTML = `
  <div class="auth-wrap auth-v2">
    <header class="auth-topbar">
      <a class="auth-brand" href="/" aria-label="Padhora home">
        <img src="/logo.png" alt="Padhora">
        <span>padhora<span class="brand-dot">.</span></span>
      </a>
      <div class="auth-top-actions">
        <span class="secure-note"><i></i> Your student workspace</span>
        <a href="/" class="auth-home-link">Home <span aria-hidden="true">↗</span></a>
      </div>
    </header>
    <main class="auth-main">
      <section class="auth-intro">
        <div class="auth-kicker"><span>✦</span> BUILT FOR YOUR CAMPUS LIFE</div>
        <h1>Make room for<br><span class="accent">what matters.</span></h1>
        <p class="lede">Your classes, study plans and campus community — organised in one calm, focused space.</p>
        <div class="auth-feature-grid">
          <div class="auth-feature"><span class="feature-icon">◷</span><div><b>Stay on schedule</b><small>Timetables, reminders and attendance.</small></div></div>
          <div class="auth-feature"><span class="feature-icon">✦</span><div><b>Make progress</b><small>Focus sessions, streaks and points.</small></div></div>
          <div class="auth-feature"><span class="feature-icon">⌘</span><div><b>Learn together</b><small>Section chat, notes, PYQs and doubts.</small></div></div>
          <div class="auth-feature"><span class="feature-icon">↗</span><div><b>Pick up anywhere</b><small>One account across web and Android.</small></div></div>
        </div>
        <div class="auth-footnote"><span>✧</span> A little more organised. A lot more intentional.</div>
      </section>
      <section class="auth-card auth-card-v2">
        <div class="auth-card-mark"><img src="/logo.png" alt=""><span>PADHORA ACCOUNT</span></div>
        <h2>${tab === 'in' ? 'Welcome back' : 'Join Padhora'}</h2>
        <p class="muted small">${tab === 'in' ? 'Sign in to continue where you left off.' : 'Create your account and get started.'}</p>
        <div class="tabbar">
          <button type="button" data-auth-tab="in" class="${tab === 'in' ? 'active' : ''}">Sign in</button>
          <button type="button" data-auth-tab="up" class="${tab === 'up' ? 'active' : ''}">Create account</button>
        </div>
        <form id="auth-form">
          ${tab === 'up' ? `<label class="field"><span>Your name</span><input name="name" autocomplete="name" required placeholder="Enter your name"></label>` : ''}
          <label class="field"><span>Email address</span><input name="email" type="email" autocomplete="email" required placeholder="you@college.edu"></label>
          <label class="field"><span>Password</span><input name="password" type="password" autocomplete="${tab === 'in' ? 'current-password' : 'new-password'}" required minlength="6" placeholder="At least 6 characters"></label>
          ${tab === 'up' ? `<label class="field"><span>Referral code <em>(optional)</em></span><input name="referral" placeholder="Enter referral code" style="text-transform:uppercase"></label>` : ''}
          <button class="btn block auth-submit" type="submit" ${S.authBusy ? 'disabled' : ''}>${S.authBusy ? 'Please wait…' : (tab === 'in' ? 'Sign in to Padhora' : 'Create my account')} <span aria-hidden="true">→</span></button>
          <div class="form-error" role="alert">${esc(S.authError)}</div>
        </form>
        <div class="auth-links">${tab === 'in' ? 'New to Padhora? Create an account above.' : 'Already have an account? Choose Sign in.'}</div>
        <div class="auth-card-bottom"><span>🔒</span> Your account is protected by secure sign-in.</div>
      </section>
    </main>
    ${downloadsHtml()}
  </div>`;

  $$('[data-auth-tab]').forEach((b) => b.onclick = () => { S.authTab = b.dataset.authTab; S.authError = ''; render(); });
  $('#auth-form').onsubmit = (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    if (tab === 'in') signIn(f.get('email'), f.get('password'));
    else signUp(f.get('name'), f.get('email'), f.get('password'), f.get('referral') || '');
  };
}

function androidReleaseUrl() {
  const raw = ANDROID_RELEASE && ANDROID_RELEASE.downloadUrl;
  if (!raw) return 'https://github.com/harshit2k9/Padhora/releases';
  try {
    const url = new URL(raw, location.origin);
    if (url.protocol !== 'https:' || url.hostname !== 'github.com') return 'https://github.com/harshit2k9/Padhora/releases';
    return url.href;
  } catch (_) {
    return 'https://github.com/harshit2k9/Padhora/releases';
  }
}

async function loadAndroidRelease() {
  try {
    const response = await fetch(ANDROID_MANIFEST_URL + '?t=' + Date.now(), { cache: 'no-store' });
    if (!response.ok) return;
    const data = await response.json();
    if (!data || typeof data !== 'object') return;
    ANDROID_RELEASE = data;
    const link = document.getElementById('android-apk-download');
    const version = document.getElementById('android-apk-version');
    const tag = document.getElementById('android-apk-tag');
    if (link) link.href = androidReleaseUrl();
    if (version) version.textContent = data.latestVersionName ? 'Latest version · v' + data.latestVersionName : 'Android release';
    if (tag) tag.textContent = data.downloadUrl && data.downloadUrl.includes('/releases/download/') ? 'Download APK' : 'View releases';
  } catch (_) {
    // The web app remains usable if release metadata is temporarily unavailable.
  }
}

function downloadsHtml() {
  const direct = Boolean(ANDROID_RELEASE && ANDROID_RELEASE.downloadUrl && ANDROID_RELEASE.downloadUrl.includes('/releases/download/'));
  return `<div class="downloads">
    <div class="dl-head"><h3>Get Padhora on your phone</h3><span class="muted small">Same account and data as the web app.</span></div>
    <div class="dl-grid">
      <a class="dl" id="android-apk-download" href="${androidReleaseUrl()}" target="_blank" rel="noopener">
        <div class="logo">🤖</div>
        <div><b>Android APK</b><span id="android-apk-version">${direct && ANDROID_RELEASE.latestVersionName ? 'Latest version · v' + esc(ANDROID_RELEASE.latestVersionName) : 'Official Padhora releases'}</span></div>
        <span class="tag" id="android-apk-tag">${direct ? 'Download APK' : 'View releases'}</span>
      </a>
    </div>
  </div>`;
}

function renderShell() {
  if (!NAV.some(([id]) => id === S.view)) S.view = 'today';
  const groupName = S.active ? S.active.name : 'No group yet';
  const unread = S.notifications.filter((n) => !n.is_read).length;
  const navGroups = [
    ['YOUR DAY', ['today', 'schedule', 'focus']],
    ['LEARN', ['section', 'exams', 'assignments', 'attendance', 'resources', 'doubts']],
    ['PROGRESS', ['rank', 'stats']],
    ['WORKSPACE', ['search', 'notifications', 'groups', 'settings']],
  ];
  const navHtml = navGroups.map(([heading, ids]) => {
    const items = ids.map((id) => {
      const item = NAV.find(([key]) => key === id);
      if (!item) return '';
      const [, ico, label] = item;
      const badge = id === 'notifications' ? (unread ? `<span class="badge" data-unread>${unread > 9 ? '9+' : unread}</span>` : '<span class="badge hidden" data-unread>0</span>') : '';
      return `<button class="nav-item ${S.view === id ? 'active' : ''}" data-view="${id}"><span class="ico">${ico}</span><span>${label}</span>${badge}</button>`;
    }).join('');
    return `<div class="side-nav-group"><div class="side-nav-heading">${heading}</div>${items}</div>`;
  }).join('');

  $('#app').innerHTML = `
  <div class="shell">
    <aside class="side">
      <div class="brand side-brand"><img src="/logo.png" alt="Padhora logo"><span class="name">Padhora</span><span class="side-brand-tag">STUDENT SPACE</span></div>
      <div class="side-navigation">${navHtml}</div>
      <div class="me">
        ${avatarHtml(S.me.name, S.me.color, 36)}
        <div class="grow">
          <div class="ellipsis" style="font-weight:700;font-size:12.5px">${esc(S.me.name)}</div>
          <div class="tiny muted ellipsis">${esc(groupName)}</div>
        </div>
      </div>
    </aside>
    <div class="main">
      <div class="topbar">
        <div class="topbar-context">
          <span class="topbar-mobile-brand"><img src="/logo.png" alt=""> Padhora</span>
          <div class="topbar-breadcrumb"><span>Workspace</span><b>/</b><strong>${esc((NAV.find(([id]) => id === S.view) || ['today','','Today'])[2])}</strong></div>
          ${S.active ? `<span class="topbar-group"><i></i>${esc(S.active.name)}</span>` : '<span class="topbar-group">Personal workspace</span>'}
        </div>
        <div class="topbar-actions">
          <span class="points-pill"><span>★</span> ${asInt(S.me.points)} pts</span>
          <button class="icon-btn topbar-alert" data-view="notifications" title="Notifications" aria-label="Notifications">◉${unread ? `<i>${unread > 9 ? '9+' : unread}</i>` : ''}</button>
          <button class="topbar-profile" data-view="settings" title="Profile and settings">${avatarHtml(S.me.name, S.me.color, 32)}</button>
        </div>
      </div>
      <nav class="mobile-nav" aria-label="Application navigation">${NAV.map(([id, ico, label]) => `<button data-view="${id}" class="${S.view === id ? 'active' : ''}" aria-current="${S.view === id ? 'page' : 'false'}"><span>${ico}</span><small>${label}</small></button>`).join('')}</nav>
      <div class="page" id="view"></div>
    </div>
  </div>`;

  $$('[data-view]').forEach((b) => b.onclick = () => { S.view = b.dataset.view; render(); });
  renderView();
  updateUnreadBadges();
}

function renderView() {
  const host = $('#view');
  if (!host) return;
  if (!S.active && !['groups', 'settings', 'notifications', 'schedule', 'today', 'stats', 'rank', 'focus', 'search'].includes(S.view)) {
    S.view = 'groups';
  }
  const fn = Views[S.view] || Views.today;
  host.innerHTML = fn();
  Views.mount && Views.mount[S.view] && Views.mount[S.view]();
}

function renderMessagesOnly() {
  if (S.view !== 'section') return;
  const host = $('#chat-scroll');
  if (!host) return;
  host.innerHTML = chatMessagesHtml();
  const box = $('#chat-scroll');
  box.scrollTop = box.scrollHeight;
}

function chatMessagesHtml() {
  if (!S.messages.length) {
    return `<div class="empty"><div class="big">💬</div><b>Say hello to your section</b>Share doubts, notes, PYQs and lab files. Everything here is visible only to your section.</div>`;
  }
  let out = '';
  let lastDay = '';
  for (const m of S.messages) {
    const key = dayKey(new Date(m.created_at));
    if (key !== lastDay) { out += `<div class="day-sep">${esc(prettyDay(m.created_at))}</div>`; lastDay = key; }
    const mine = m.user_id === S.me.id;
    const author = S.people.find((p) => p.id === m.user_id) || {};
    const color = author.color || '#4c8dff';
    out += `<div class="msg ${mine ? 'mine' : ''}">
      ${mine ? '' : avatarHtml(author.name || 'Student', color, 28)}
      <div class="bubble">
        ${mine ? '' : `<div class="author" style="color:${color}">${esc(author.name || 'Student')}</div>`}
        ${m.body ? `<div class="body">${esc(m.body)}</div>` : ''}
        ${m.file_url ? `<a class="file-chip" href="${esc(m.file_url)}" target="_blank" rel="noopener">📄 <span class="ellipsis">${esc(m.file_name || 'Study material')}</span></a>` : ''}
        <div class="time">${new Date(m.created_at).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })}</div>
      </div>
    </div>`;
  }
  return out;
}

/* ---------------------------------------------------------------- utils */
function safeLink(url) {
  return /^https?:\/\//i.test(String(url || '')) ? url : '#';
}
/// Hours for one attendance mark, taken from the timetable slots scheduled
/// for that subject on that date. Falls back to 1 hour when none match.
function attendanceHours(row) {
  if (!row) return 1;
  const key = String(row.on_date || '').slice(0, 10);
  const day = key ? parseDay(key) : new Date();
  const slots = entriesOnDate(S.entries, day).filter((e) => e.kind === 'class' && e.subject === row.subject);
  const total = slots.reduce((sum, e) => sum + entryHours(e), 0);
  return total > 0 ? total : 1;
}
/// Scheduled length of a timetable slot in hours (e.g. 9:00–11:00 = 2).
function entryHours(entry) {
  const minutes = asInt(entry && entry.end_min) - asInt(entry && entry.start_min);
  if (minutes <= 0) return 1;
  return Math.round((minutes / 60) * 100) / 100;
}
function fmtHrs(hours) {
  const n = Math.round((Number(hours) || 0) * 10) / 10;
  return `${String(n).replace(/\.0$/, '')}h`;
}
function myAttendanceSummary() {
  const bySubject = {};
  for (const row of S.attendance) {
    if (row.status === 'cancelled' || row.status === 'pending') continue;
    const s = bySubject[row.subject] || (bySubject[row.subject] = { subject: row.subject, present: 0, total: 0 });
    const h = attendanceHours(row);
    s.total += h;
    if (row.status === 'present') s.present += h;
  }
  return Object.values(bySubject).map((s) => ({ ...s, percent: s.total ? Math.round((s.present / s.total) * 100) : 0 }));
}
function streakDays() {
  const days = new Set(S.completions.map((m) => m.split('|')[1]));
  let streak = 0;
  const cursor = new Date();
  for (;;) {
    const key = dayKey(cursor);
    if (days.has(key)) { streak += 1; cursor.setDate(cursor.getDate() - 1); continue; }
    if (streak === 0 && key === dayKey(new Date())) { cursor.setDate(cursor.getDate() - 1); continue; }
    break;
  }
  return streak;
}
/* ------------------------------------------- timetable date exceptions */
function exceptionsKey() {
  const uid = (S.me && S.me.id) || (S.session && S.session.user && S.session.user.id);
  return uid ? `padhora_timetable_exceptions_${uid}` : '';
}
function loadTimetableExceptions() {
  S.timetableExceptions = { skippedDates: {}, dayOverrides: {} };
  const key = exceptionsKey();
  if (!key) return;
  try {
    const raw = JSON.parse(localStorage.getItem(key) || '{}');
    S.timetableExceptions = {
      skippedDates: raw.skippedDates && typeof raw.skippedDates === 'object' ? raw.skippedDates : {},
      dayOverrides: raw.dayOverrides && typeof raw.dayOverrides === 'object' ? raw.dayOverrides : {},
    };
  } catch (_) { S.timetableExceptions = { skippedDates: {}, dayOverrides: {} }; }
}
function saveTimetableExceptions() {
  const key = exceptionsKey();
  if (!key) return;
  try { localStorage.setItem(key, JSON.stringify(S.timetableExceptions)); } catch (_) {}
}
function clearEntryExceptions(id) {
  delete S.timetableExceptions.skippedDates[id];
  for (const key of Object.keys(S.timetableExceptions.dayOverrides)) {
    if (key.startsWith(`${id}|`)) delete S.timetableExceptions.dayOverrides[key];
  }
}
function isSeriesEntry(entry) {
  return entry.kind === 'study' || entry.is_repeating !== false;
}
function entryStartsOn(entry) {
  return entry.start_date ? parseDay(String(entry.start_date).slice(0, 10)) : null;
}
function entryEndsOn(entry) {
  return entry.end_date ? parseDay(String(entry.end_date).slice(0, 10)) : null;
}
/// True when [entry] shows on [date]. Study blocks run every day from
/// start_date. A repeating class runs on its weekday from start_date until
/// end_date. A one-off class runs only on its start_date.
function entryOccursOn(entry, date) {
  const day = dateOnly(date);
  const start = entryStartsOn(entry);
  const end = entryEndsOn(entry);
  if (start && day < start) return false;
  if (end && day > end) return false;
  if (entry.kind === 'study') return true;
  if (entry.is_repeating === false) {
    return start ? day.getTime() === start.getTime() : (weekdayIndex(day) + 1) === asInt(entry.weekday);
  }
  return (weekdayIndex(day) + 1) === asInt(entry.weekday);
}
/// Effective slots for [date]: start/end dates, weekly or daily repeats,
/// one-day skips and one-day edits are all applied here.
function entriesOnDate(list, date) {
  const key = dayKey(date);
  const skipped = S.timetableExceptions.skippedDates;
  const overrides = S.timetableExceptions.dayOverrides;
  const out = [];
  for (const e of list) {
    const override = overrides[`${e.id}|${key}`];
    if (override) { out.push(override); continue; }
    if (Array.isArray(skipped[e.id]) && skipped[e.id].includes(key)) continue;
    if (entryOccursOn(e, date)) out.push(e);
  }
  return out.sort((a, b) => asInt(a.start_min) - asInt(b.start_min));
}
function visibleEntries() {
  return S.entries.filter((e) => S.groupFilter == null || asInt(e.section_id) === asInt(S.groupFilter));
}
function entriesForDay(date) {
  return entriesOnDate(visibleEntries(), date);
}
function isDoneOn(entry, key) { return S.completions.includes(`${entry.id}|${key}`); }
function isDoneToday(entry, key) { return isDoneOn(entry, key); }
function isAdminOf(sectionId) {
  if (sectionId == null) return false;
  return S.groups.some((g) => asInt(g.id) === asInt(sectionId) && g.role === 'admin');
}
function mondayForWeek() {
  const d = startOfWeek(new Date());
  d.setDate(d.getDate() + 7 * asInt(S.weekOffset));
  return d;
}
function selectedWeekDay() { return asInt(S.schedDay) || weekdayIndex(new Date()) + 1; }
function selectedDateKey() {
  const d = mondayForWeek();
  d.setDate(d.getDate() + selectedWeekDay() - 1);
  return dayKey(d);
}
function dateKeyForWeekday(weekday) {
  const d = mondayForWeek();
  d.setDate(d.getDate() + asInt(weekday) - 1);
  return dayKey(d);
}
function groupFilterBar() {
  if (S.groups.length < 2) return '';
  return `<div class="wrap" style="margin-bottom:12px">
    <button class="chip ${S.groupFilter == null ? 'active' : ''}" data-gfilter="all">All groups</button>
    ${S.groups.map((g) => `<button class="chip ${asInt(S.groupFilter) === asInt(g.id) ? 'active' : ''}" data-gfilter="${g.id}">${esc(g.name)}</button>`).join('')}
  </div>`;
}
function wireGroupFilter() {
  $$('[data-gfilter]').forEach((b) => b.onclick = () => {
    S.groupFilter = b.dataset.gfilter === 'all' ? null : asInt(b.dataset.gfilter);
    render();
  });
}
function nextSlot() {
  const now = new Date();
  const key = dayKey(now);
  const nowMin = now.getHours() * 60 + now.getMinutes();
  const today = entriesForDay(now).filter((e) => asInt(e.end_min) > nowMin);
  if (today.length) return { entry: today[0], key, today: true };
  for (let i = 1; i <= 7; i++) {
    const d = new Date(now); d.setDate(d.getDate() + i);
    const list = entriesForDay(d);
    if (list.length) return { entry: list[0], key: dayKey(d), today: false };
  }
  return null;
}
function groupMembers() {
  if (S.members.length) return S.members;
  if (!S.active) return [];
  return S.people.filter((p) => p.section_id === S.active.id)
    .map((p) => ({ id: p.id, name: p.name, email: p.email, role: p.role, points: p.points, is_me: p.id === S.me.id }));
}

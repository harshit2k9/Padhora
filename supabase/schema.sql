-- ============================================================
--  StudyHive — Supabase schema, policies, triggers
--  Paste this whole file into Supabase → SQL Editor → Run.
--  Safe to re-run: every object is created with IF NOT EXISTS
--  or OR REPLACE.
-- ============================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------
-- 1. Sections (class groups)
--    Groups are not seeded: a section admin creates one after
--    signing up, and everybody else joins with its invite code.
-- ------------------------------------------------------------
create table if not exists public.sections (
  id serial primary key,
  name text not null unique,
  branch text not null default 'CSE',
  year int not null default 3,
  description text not null default '',
  invite_code text,
  created_by uuid
);

-- Columns added after the first release: keep older databases in step.
alter table public.sections add column if not exists description text not null default '';
alter table public.sections add column if not exists invite_code text;
alter table public.sections add column if not exists created_by uuid;

alter table public.sections enable row level security;
-- Invite codes must stay secret, so the table itself is not readable.
-- Group data comes from section_directory(), which reveals your own
-- group's invite code only.
drop policy if exists "sections_read" on public.sections;
revoke select on public.sections from anon, authenticated;

-- No direct writes either: create_section(), join_section() and
-- regenerate_invite_code() are the only doors in.
revoke insert, update, delete on public.sections from anon, authenticated;

-- ------------------------------------------------------------
-- 2. Profiles (one row per auth user)
-- ------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null default 'Student',
  email text,
  section_id int references public.sections(id),
  role text not null default 'student' check (role in ('student', 'admin')),
  points int not null default 0,
  referral_code text unique,
  referred_by uuid references public.profiles(id) on delete set null,
  color text not null default '#7C5CFF',
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "profiles_read" on public.profiles;
create policy "profiles_read" on public.profiles
  for select to authenticated using (true);

drop policy if exists "profiles_update_self" on public.profiles;
create policy "profiles_update_self" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Helpers used by policies. SECURITY DEFINER avoids recursive RLS lookups.
create or replace function public.my_section()
returns int language sql stable security definer set search_path = public as $$
  select section_id from public.profiles where id = auth.uid();
$$;

create or replace function public.my_role()
returns text language sql stable security definer set search_path = public as $$
  select coalesce(role, 'student') from public.profiles where id = auth.uid();
$$;

-- Points ledger
create table if not exists public.points_events (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delta int not null,
  reason text not null,
  created_at timestamptz not null default now()
);
alter table public.points_events enable row level security;
drop policy if exists "points_read" on public.points_events;
create policy "points_read" on public.points_events for select to authenticated using (true);

create or replace function public.award_points(p_user uuid, p_delta int, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set points = points + p_delta where id = p_user;
  insert into public.points_events (user_id, delta, reason) values (p_user, p_delta, p_reason);
end $$;

-- Users may edit their profile, but never their own points, role or join date.
create or replace function public.guard_profile()
returns trigger language plpgsql as $$
begin
  if current_user <> 'postgres' then
    new.points := old.points;
    new.role := old.role;
    new.created_at := old.created_at;
    new.referred_by := old.referred_by;
    -- Groups are join-only: membership changes go through join_section()
    -- or create_section(), never a direct profile update.
    new.section_id := old.section_id;
  end if;
  return new;
end $$;
drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.guard_profile();

-- ------------------------------------------------------------
-- 3. New signup -> profile, referral bonus
-- ------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_section int;
  v_ref text;
  v_referrer uuid;
  v_name text;
  v_code text;
  v_colors text[] := array['#7C5CFF','#22C1A6','#FF8A4C','#FF5D8F','#4C9AFF','#F5C451','#A78BFA'];
begin
  v_section := nullif(new.raw_user_meta_data->>'section_id', '')::int;
  v_ref := upper(nullif(trim(coalesce(new.raw_user_meta_data->>'referral_code', '')), ''));
  v_name := coalesce(nullif(trim(coalesce(new.raw_user_meta_data->>'name', '')), ''), split_part(new.email, '@', 1));
  v_code := upper(substr(regexp_replace(v_name, '[^a-zA-Z]', '', 'g'), 1, 4)) || upper(substr(md5(new.id::text), 1, 4));

  if v_ref is not null and v_ref <> '' then
    select id into v_referrer from public.profiles where referral_code = v_ref;
  end if;

  insert into public.profiles (id, name, email, section_id, referral_code, referred_by, color)
  values (new.id, v_name, new.email, v_section, v_code, v_referrer,
          v_colors[1 + floor(random() * array_length(v_colors, 1))::int])
  on conflict (id) do nothing;

  if v_referrer is not null then
    perform public.award_points(v_referrer, 100, 'Referral bonus · ' || v_name);
    perform public.award_points(new.id, 100, 'Joined with a referral code');
  end if;

  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ------------------------------------------------------------
-- 4. Timetable
-- ------------------------------------------------------------
create table if not exists public.timetable (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references public.profiles(id) on delete cascade,
  -- Optional: students can keep a personal timetable before joining a group.
  section_id int references public.sections(id) on delete cascade,
  subject text not null,
  topic text not null default '',
  weekday int not null check (weekday between 1 and 7),   -- 1 = Monday
  start_min int not null check (start_min between 0 and 1439),
  end_min int not null check (end_min between 1 and 1440),
  kind text not null default 'class' check (kind in ('class', 'study')),
  room text not null default '',
  is_shared boolean not null default false,
  is_repeating boolean not null default true,
  created_at timestamptz not null default now(),
  check (end_min > start_min)
);

-- Older databases had a required section: personal slots are allowed now.
alter table public.timetable alter column section_id drop not null;
-- One-off study blocks (non-repeating) were added later.
alter table public.timetable add column if not exists is_repeating boolean not null default true;
-- Repeating slots start on a date and can stop on an end date.
alter table public.timetable add column if not exists start_date date;
alter table public.timetable add column if not exists end_date date;

alter table public.timetable enable row level security;

drop policy if exists "timetable_read" on public.timetable;
create policy "timetable_read" on public.timetable
  for select to authenticated using (
    owner_id = auth.uid()
    or (is_shared = true and section_id = public.my_section())
  );

drop policy if exists "timetable_insert" on public.timetable;
create policy "timetable_insert" on public.timetable
  for insert to authenticated with check (
    (is_shared = false and owner_id = auth.uid()
      and section_id is not distinct from public.my_section())
    or (is_shared = true and section_id = public.my_section()
      and public.my_role() = 'admin')
  );

drop policy if exists "timetable_update" on public.timetable;
create policy "timetable_update" on public.timetable
  for update to authenticated using (
    owner_id = auth.uid() or (is_shared = true and public.my_role() = 'admin' and section_id = public.my_section())
  );

drop policy if exists "timetable_delete" on public.timetable;
create policy "timetable_delete" on public.timetable
  for delete to authenticated using (
    owner_id = auth.uid() or (is_shared = true and public.my_role() = 'admin' and section_id = public.my_section())
  );

-- ------------------------------------------------------------
-- 5. Notifications
-- ------------------------------------------------------------
create table if not exists public.notifications (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null default '',
  kind text not null default 'system',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.notifications enable row level security;

drop policy if exists "notifications_read" on public.notifications;
create policy "notifications_read" on public.notifications for select to authenticated using (user_id = auth.uid());

drop policy if exists "notifications_update" on public.notifications;
create policy "notifications_update" on public.notifications for update to authenticated using (user_id = auth.uid());

create or replace function public.notify_section(p_section int, p_title text, p_body text, p_kind text default 'section')
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (user_id, title, body, kind)
  select id, p_title, p_body, p_kind from public.profiles where section_id = p_section;
end $$;

create or replace function public.on_shared_timetable()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.is_shared then
    perform public.notify_section(
      new.section_id,
      'Section timetable updated',
      new.subject || ' · ' || to_char(make_time(new.start_min / 60, new.start_min % 60, 0), 'HH24:MI') || ' added by your class admin',
      'timetable'
    );
  end if;
  return new;
end $$;
drop trigger if exists timetable_shared_notify on public.timetable;
create trigger timetable_shared_notify after insert on public.timetable
  for each row execute function public.on_shared_timetable();

-- ------------------------------------------------------------
-- 6. Completions (points on completion)
-- ------------------------------------------------------------
create table if not exists public.completions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  entry_id uuid not null references public.timetable(id) on delete cascade,
  on_date date not null,
  -- Kept as a toggle so un-ticking and re-ticking a slot can never farm points.
  done boolean not null default true,
  created_at timestamptz not null default now(),
  unique (user_id, entry_id, on_date)
);
alter table public.completions enable row level security;

drop policy if exists "completions_own" on public.completions;
create policy "completions_own" on public.completions
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.on_completion()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_kind text; v_points int;
begin
  if new.done = false then
    return new;
  end if;
  select kind into v_kind from public.timetable where id = new.entry_id;
  v_points := case when v_kind = 'study' then 10 else 8 end;
  perform public.award_points(new.user_id, v_points, 'Completed a ' || coalesce(v_kind, 'study') || ' session');
  return new;
end $$;
drop trigger if exists completion_points on public.completions;
create trigger completion_points after insert on public.completions
  for each row execute function public.on_completion();

-- ------------------------------------------------------------
-- 6b. Focus sessions (Pomodoro timer -> real focus minutes)
--     Points are computed here, never trusted from the client.
-- ------------------------------------------------------------
create table if not exists public.focus_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  entry_id uuid references public.timetable(id) on delete set null,
  subject text not null default '',
  on_date date not null default current_date,
  minutes int not null check (minutes between 1 and 600),
  -- Filled by the trigger below, never accepted from the app.
  points int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.focus_sessions enable row level security;

drop policy if exists "focus_sessions_own" on public.focus_sessions;
create policy "focus_sessions_own" on public.focus_sessions
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create index if not exists focus_sessions_user_date_idx
  on public.focus_sessions (user_id, on_date desc);

create or replace function public.on_focus_session()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_awarded int;
  v_today int;
begin
  -- Reward at most 4 focused hours per day, so a stuck timer or a tampered
  -- client can add time but not farm the leaderboard overnight.
  select coalesce(sum(minutes), 0) into v_today
    from public.focus_sessions
   where user_id = new.user_id and on_date = new.on_date;
  v_awarded := greatest(0, least(new.minutes, 240 - v_today));
  new.points := (v_awarded / 5) * 2;   -- 2 points per 5 focused minutes
  if new.points > 0 then
    perform public.award_points(
      new.user_id,
      new.points,
      'Focused ' || v_awarded || ' min'
        || case when new.subject = '' then '' else ' · ' || new.subject end
    );
  end if;
  return new;
end $$;

drop trigger if exists focus_session_points on public.focus_sessions;
create trigger focus_session_points before insert on public.focus_sessions
  for each row execute function public.on_focus_session();

-- ------------------------------------------------------------
-- 7. Attendance
-- ------------------------------------------------------------
create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null,
  on_date date not null,
  status text not null check (status in ('present', 'absent', 'cancelled')),
  created_at timestamptz not null default now(),
  unique (user_id, subject, on_date)
);
alter table public.attendance enable row level security;

drop policy if exists "attendance_own" on public.attendance;
create policy "attendance_own" on public.attendance
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.on_attendance()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'present' then
    perform public.award_points(new.user_id, 5, 'Attended ' || new.subject);
  end if;
  return new;
end $$;
drop trigger if exists attendance_points on public.attendance;
create trigger attendance_points after insert on public.attendance
  for each row execute function public.on_attendance();

-- ------------------------------------------------------------
-- 8. Exams
-- ------------------------------------------------------------
create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  section_id int not null references public.sections(id) on delete cascade,
  subject text not null,
  title text not null default '',
  exam_date date not null,
  start_time time not null default '09:00',
  duration_min int not null default 120,
  room text not null default '',
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.exams enable row level security;

drop policy if exists "exams_read" on public.exams;
create policy "exams_read" on public.exams for select to authenticated using (section_id = public.my_section());

-- Any member may add an exam manually. Editing and deleting is limited to
-- whoever added it, plus the section admin.
drop policy if exists "exams_write" on public.exams;
create policy "exams_write" on public.exams for insert to authenticated
  with check (section_id = public.my_section());

drop policy if exists "exams_update" on public.exams;
create policy "exams_update" on public.exams for update to authenticated
  using (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'))
  with check (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'));

drop policy if exists "exams_delete" on public.exams;
create policy "exams_delete" on public.exams for delete to authenticated
  using (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'));

create or replace function public.on_exam_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_section(
    new.section_id,
    'Exam scheduled · ' || new.subject,
    to_char(new.exam_date, 'Mon DD') || ' at ' || to_char(new.start_time, 'HH24:MI') || ' · ' || new.room,
    'exam'
  );
  return new;
end $$;
drop trigger if exists exam_notify on public.exams;
create trigger exam_notify after insert on public.exams
  for each row execute function public.on_exam_insert();

-- ------------------------------------------------------------
-- 9. Assignments + submissions
-- ------------------------------------------------------------
create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  section_id int not null references public.sections(id) on delete cascade,
  subject text not null,
  title text not null,
  details text not null default '',
  due_at timestamptz not null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.assignments enable row level security;

drop policy if exists "assignments_read" on public.assignments;
create policy "assignments_read" on public.assignments for select to authenticated using (section_id = public.my_section());

-- Same manual option as exams: members can add, the author or the section
-- admin can remove.
drop policy if exists "assignments_write" on public.assignments;
create policy "assignments_write" on public.assignments for insert to authenticated
  with check (section_id = public.my_section());

drop policy if exists "assignments_update" on public.assignments;
create policy "assignments_update" on public.assignments for update to authenticated
  using (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'))
  with check (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'));

drop policy if exists "assignments_delete" on public.assignments;
create policy "assignments_delete" on public.assignments for delete to authenticated
  using (section_id = public.my_section()
    and (created_by = auth.uid() or public.my_role() = 'admin'));

create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  submitted_at timestamptz not null default now(),
  unique (assignment_id, user_id)
);
alter table public.submissions enable row level security;

drop policy if exists "submissions_own" on public.submissions;
create policy "submissions_own" on public.submissions
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.on_submission()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_due timestamptz;
begin
  select due_at into v_due from public.assignments where id = new.assignment_id;
  if v_due is not null and now() <= v_due then
    perform public.award_points(new.user_id, 25, 'Assignment submitted on time');
  else
    perform public.award_points(new.user_id, 5, 'Assignment submitted late');
  end if;
  return new;
end $$;
drop trigger if exists submission_points on public.submissions;
create trigger submission_points after insert on public.submissions
  for each row execute function public.on_submission();

create or replace function public.on_assignment_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_section(
    new.section_id,
    'New assignment · ' || new.subject,
    new.title || ' · due ' || to_char(new.due_at, 'Mon DD, HH24:MI'),
    'assignment'
  );
  return new;
end $$;
drop trigger if exists assignment_notify on public.assignments;
create trigger assignment_notify after insert on public.assignments
  for each row execute function public.on_assignment_insert();

-- ------------------------------------------------------------
-- 10. Section chat
-- ------------------------------------------------------------
create table if not exists public.messages (
  id bigserial primary key,
  section_id int not null references public.sections(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null default '',
  file_url text,
  file_name text,
  created_at timestamptz not null default now()
);
alter table public.messages enable row level security;

drop policy if exists "messages_read" on public.messages;
create policy "messages_read" on public.messages for select to authenticated using (section_id = public.my_section());

drop policy if exists "messages_insert" on public.messages;
create policy "messages_insert" on public.messages for insert to authenticated
  with check (section_id = public.my_section() and user_id = auth.uid());

drop policy if exists "messages_delete" on public.messages;
create policy "messages_delete" on public.messages for delete to authenticated
  using (user_id = auth.uid() or public.my_role() = 'admin');

-- Realtime for the chat
do $$
begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null;
end $$;

-- ------------------------------------------------------------
-- 11. Storage bucket for study material
-- ------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('materials', 'materials', true)
on conflict (id) do nothing;

drop policy if exists "materials_read" on storage.objects;
create policy "materials_read" on storage.objects
  for select using (bucket_id = 'materials');

drop policy if exists "materials_upload" on storage.objects;
create policy "materials_upload" on storage.objects
  for insert to authenticated with check (bucket_id = 'materials');

drop policy if exists "materials_delete" on storage.objects;
create policy "materials_delete" on storage.objects
  for delete to authenticated using (bucket_id = 'materials' and owner = auth.uid());

-- ------------------------------------------------------------
-- 12. Leaderboard helpers
-- ------------------------------------------------------------
create or replace function public.weekly_points()
returns table (user_id uuid, points bigint)
language sql stable security definer set search_path = public as $$
  select user_id, sum(delta)::bigint
  from public.points_events
  where created_at > now() - interval '7 days'
  group by user_id;
$$;

-- ------------------------------------------------------------
-- 13. Groups — create, search, join with an invite link
--     Sections are never picked during registration. A student
--     creates the group (becoming its section admin) and shares
--     the invite code/link; everyone else joins after signing in.
-- ------------------------------------------------------------
-- Backfill any groups that existed before invite codes.
update public.sections
   set invite_code = upper(encode(gen_random_bytes(4), 'hex'))
 where invite_code is null or invite_code = '';

-- Groups created outside create_section() still get a code.
alter table public.sections
  alter column invite_code set default upper(encode(gen_random_bytes(4), 'hex'));
alter table public.sections alter column invite_code set not null;
create unique index if not exists sections_invite_code_key
  on public.sections (invite_code);

-- Creating a group makes you its section admin, and moves you into it.
create or replace function public.create_section(
  p_name text,
  p_branch text default '',
  p_year int default 1,
  p_description text default ''
) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_row public.sections;
begin
  if auth.uid() is null then
    raise exception 'Sign in to create a group';
  end if;
  if v_name = '' then
    raise exception 'Give your group a name';
  end if;

  insert into public.sections (name, branch, year, description, created_by)
  values (
    v_name,
    coalesce(nullif(btrim(p_branch), ''), 'General'),
    greatest(coalesce(p_year, 1), 1),
    btrim(coalesce(p_description, '')),
    auth.uid()
  )
  returning * into v_row;

  update public.profiles
     set section_id = v_row.id, role = 'admin'
   where id = auth.uid();

  -- The table is not readable, so hand back the invite code; the app then
  -- reloads the group through section_directory().
  return v_row.invite_code;
end $$;

-- Joining always needs the invite code or the full invite link.
create or replace function public.join_section(p_code text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_raw text := btrim(coalesce(p_code, ''));
  v_code text;
  v_row public.sections;
begin
  if auth.uid() is null then
    raise exception 'Sign in to join a group';
  end if;

  -- Accept a bare code, an invite link (...?code=ABC) or .../join/ABC.
  v_code := upper(coalesce(
    nullif(substring(v_raw from 'code=([A-Za-z0-9_-]+)'), ''),
    nullif(substring(v_raw from '([A-Za-z0-9_-]+)\s*$'), ''),
    v_raw
  ));

  if v_code = '' then
    raise exception 'Enter the invite code from your group admin';
  end if;

  select * into v_row from public.sections where upper(invite_code) = v_code;
  if v_row.id is null then
    raise exception 'That invite code does not match any group';
  end if;

  update public.profiles
     set section_id = v_row.id,
         role = case when v_row.created_by = auth.uid() then 'admin' else 'student' end
   where id = auth.uid();

  return v_row.name;
end $$;

-- Searchable directory used by the "find your group" screen.
create or replace function public.section_directory(p_query text default '')
returns table (
  id int,
  name text,
  branch text,
  year int,
  description text,
  -- Only the groups you belong to hand their code back.
  invite_code text,
  member_count bigint,
  is_member boolean,
  is_admin boolean
)
language sql stable security definer set search_path = public as $$
  select s.id,
         s.name,
         s.branch,
         s.year,
         s.description,
         case when exists (select 1 from public.profiles p
                            where p.id = auth.uid() and p.section_id = s.id)
              then s.invite_code else '' end,
         (select count(*) from public.profiles p where p.section_id = s.id),
         exists (select 1 from public.profiles p
                  where p.id = auth.uid() and p.section_id = s.id),
         exists (select 1 from public.profiles p
                  where p.id = auth.uid() and p.section_id = s.id and p.role = 'admin')
  from public.sections s
  where btrim(coalesce(p_query, '')) = ''
     or s.name ilike '%' || btrim(p_query) || '%'
     or s.branch ilike '%' || btrim(p_query) || '%'
  order by s.name
  limit 50;
$$;

-- The group admin can revoke a leaked invite link.
create or replace function public.regenerate_invite_code(p_section int)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_code text;
begin
  if not exists (
    select 1 from public.sections
     where id = p_section and created_by = auth.uid()
  ) then
    raise exception 'Only the group admin can reset the invite link';
  end if;

  v_code := upper(encode(gen_random_bytes(4), 'hex'));
  update public.sections set invite_code = v_code where id = p_section;
  return v_code;
end $$;
-- ============================================================
-- 14. Attendance confirmation (auto-pending -> present/absent)
--     A class slot's end time creates a "pending" row in the app.
--     Confirming it is the only way to earn the +5 attendance points.
-- ============================================================
alter table public.attendance drop constraint if exists attendance_status_check;
-- Hours counted for each mark (the scheduled length of the class).
-- Older rows default to 1 hour so existing totals stay compatible.
alter table public.attendance add column if not exists hours numeric(5,2) not null default 1;
alter table public.attendance add constraint attendance_status_check
  check (status in ('present', 'absent', 'cancelled', 'pending'));

create or replace function public.on_attendance_confirm()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'pending' and new.status = 'present' then
    perform public.award_points(new.user_id, 5, 'Attended ' || new.subject);
  end if;
  return new;
end $$;
drop trigger if exists attendance_confirm_points on public.attendance;
create trigger attendance_confirm_points after update on public.attendance
  for each row execute function public.on_attendance_confirm();

-- ============================================================
-- 15. Section resources library (notes / PYQs / syllabus)
-- ============================================================
create table if not exists public.resources (
  id uuid primary key default gen_random_uuid(),
  section_id int not null references public.sections(id) on delete cascade,
  uploaded_by uuid references public.profiles(id) on delete set null,
  subject text not null,
  category text not null default 'notes' check (category in ('notes', 'pyqs', 'syllabus')),
  title text not null default '',
  file_path text not null,
  file_name text not null,
  file_url text not null,
  upvotes int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.resources enable row level security;

drop policy if exists "resources_read" on public.resources;
create policy "resources_read" on public.resources
  for select to authenticated using (section_id = public.my_section());
drop policy if exists "resources_insert" on public.resources;
create policy "resources_insert" on public.resources
  for insert to authenticated with check (
    section_id = public.my_section() and uploaded_by = auth.uid()
  );
drop policy if exists "resources_delete" on public.resources;
create policy "resources_delete" on public.resources
  for delete to authenticated using (
    uploaded_by = auth.uid()
    or (section_id = public.my_section() and public.my_role() = 'admin')
  );

create table if not exists public.resource_upvotes (
  resource_id uuid not null references public.resources(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (resource_id, user_id)
);
alter table public.resource_upvotes enable row level security;

drop policy if exists "resource_upvotes_read" on public.resource_upvotes;
create policy "resource_upvotes_read" on public.resource_upvotes
  for select to authenticated using (
    exists (select 1 from public.resources r
             where r.id = resource_id and r.section_id = public.my_section())
  );
drop policy if exists "resource_upvotes_write" on public.resource_upvotes;
create policy "resource_upvotes_write" on public.resource_upvotes
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.resources r
                 where r.id = resource_id and r.section_id = public.my_section())
  );
drop policy if exists "resource_upvotes_delete" on public.resource_upvotes;
create policy "resource_upvotes_delete" on public.resource_upvotes
  for delete to authenticated using (user_id = auth.uid());

create or replace function public.sync_resource_upvotes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    update public.resources set upvotes = upvotes + 1 where id = new.resource_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.resources set upvotes = greatest(0, upvotes - 1) where id = old.resource_id;
    return old;
  end if;
  return null;
end $$;
drop trigger if exists resource_upvote_count on public.resource_upvotes;
create trigger resource_upvote_count after insert or delete on public.resource_upvotes
  for each row execute function public.sync_resource_upvotes();

-- ============================================================
-- 16. Doubts / Q&A board (section scoped)
-- ============================================================
create table if not exists public.doubts (
  id uuid primary key default gen_random_uuid(),
  section_id int not null references public.sections(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null,
  title text not null,
  body text not null default '',
  image_url text,
  accepted_answer_id uuid,
  created_at timestamptz not null default now()
);
alter table public.doubts enable row level security;

drop policy if exists "doubts_read" on public.doubts;
create policy "doubts_read" on public.doubts
  for select to authenticated using (section_id = public.my_section());
drop policy if exists "doubts_insert" on public.doubts;
create policy "doubts_insert" on public.doubts
  for insert to authenticated with check (
    section_id = public.my_section() and user_id = auth.uid()
  );
drop policy if exists "doubts_update" on public.doubts;
create policy "doubts_update" on public.doubts
  for update to authenticated using (
    section_id = public.my_section()
    and (user_id = auth.uid() or public.my_role() = 'admin')
  ) with check (section_id = public.my_section());
drop policy if exists "doubts_delete" on public.doubts;
create policy "doubts_delete" on public.doubts
  for delete to authenticated using (
    user_id = auth.uid() or (section_id = public.my_section() and public.my_role() = 'admin')
  );

create table if not exists public.doubt_answers (
  id uuid primary key default gen_random_uuid(),
  doubt_id uuid not null references public.doubts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);
alter table public.doubt_answers enable row level security;

drop policy if exists "doubt_answers_read" on public.doubt_answers;
create policy "doubt_answers_read" on public.doubt_answers
  for select to authenticated using (
    exists (select 1 from public.doubts d
             where d.id = doubt_id and d.section_id = public.my_section())
  );
drop policy if exists "doubt_answers_insert" on public.doubt_answers;
create policy "doubt_answers_insert" on public.doubt_answers
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.doubts d
                 where d.id = doubt_id and d.section_id = public.my_section())
  );
drop policy if exists "doubt_answers_delete" on public.doubt_answers;
create policy "doubt_answers_delete" on public.doubt_answers
  for delete to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.doubts d
                where d.id = doubt_id and d.section_id = public.my_section()
                  and public.my_role() = 'admin')
  );

do $$ begin
  alter table public.doubts add constraint doubts_accepted_answer_fk
    foreign key (accepted_answer_id) references public.doubt_answers(id) on delete set null;
exception when duplicate_object then null; end $$;

-- Only the asker or a section admin can pin an accepted answer.
create or replace function public.accept_doubt_answer(p_doubt uuid, p_answer uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_author uuid; v_section int; v_answer_author uuid; v_title text;
begin
  select user_id, section_id, title into v_author, v_section, v_title
    from public.doubts where id = p_doubt;
  if v_author is null then raise exception 'Doubt not found'; end if;
  if v_author <> auth.uid()
     and not exists (select 1 from public.profiles
                      where id = auth.uid() and section_id = v_section and role = 'admin') then
    raise exception 'Only the author or a section admin can accept an answer';
  end if;
  if not exists (select 1 from public.doubt_answers where id = p_answer and doubt_id = p_doubt) then
    raise exception 'That answer does not belong to this doubt';
  end if;
  update public.doubts set accepted_answer_id = p_answer where id = p_doubt;
  select user_id into v_answer_author from public.doubt_answers where id = p_answer;
  if v_answer_author is not null and v_answer_author <> auth.uid() then
    insert into public.notifications (user_id, title, body, kind, link)
    values (v_answer_author, 'Your answer was accepted', left(coalesce(v_title, ''), 120),
            'doubt', 'doubt:' || p_doubt);
  end if;
end $$;
grant execute on function public.accept_doubt_answer(uuid, uuid) to authenticated;

create or replace function public.notify_doubt_answer()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_author uuid; v_title text;
begin
  select user_id, title into v_author, v_title from public.doubts where id = new.doubt_id;
  if v_author is not null and v_author <> new.user_id then
    insert into public.notifications (user_id, title, body, kind, link)
    values (v_author, 'New answer on your doubt', left(coalesce(v_title, new.body), 120),
            'doubt', 'doubt:' || new.doubt_id);
  end if;
  return new;
end $$;
drop trigger if exists doubt_answer_notify on public.doubt_answers;
create trigger doubt_answer_notify after insert on public.doubt_answers
  for each row execute function public.notify_doubt_answer();

-- ============================================================
-- 17. In-app admin tooling (section member management)
-- ============================================================
create or replace function public.section_members(p_section int)
returns table (id uuid, name text, email text, role text, points int, joined_at timestamptz, is_me boolean)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.email, p.role, p.points, p.created_at, p.id = auth.uid()
  from public.profiles p
  where p.section_id = p_section
    and exists (select 1 from public.profiles me
                 where me.id = auth.uid() and me.section_id = p_section)
  order by (p.role = 'admin') desc, p.points desc, p.name;
$$;
grant execute on function public.section_members(int) to authenticated;

create or replace function public.set_member_role(p_section int, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  if p_role not in ('admin', 'student') then
    raise exception 'Role must be admin or student';
  end if;
  select created_by into v_owner from public.sections where id = p_section;
  if not exists (select 1 from public.profiles
                  where id = auth.uid() and section_id = p_section and role = 'admin') then
    raise exception 'Only a section admin can change roles';
  end if;
  if p_user = v_owner then
    raise exception 'The group owner keeps admin rights';
  end if;
  update public.profiles set role = p_role
   where id = p_user and section_id = p_section;
end $$;
grant execute on function public.set_member_role(int, uuid, text) to authenticated;

create or replace function public.remove_section_member(p_section int, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  select created_by into v_owner from public.sections where id = p_section;
  if not exists (select 1 from public.profiles
                  where id = auth.uid() and section_id = p_section and role = 'admin') then
    raise exception 'Only a section admin can remove members';
  end if;
  if p_user = v_owner then
    raise exception 'Transfer ownership before removing the group owner';
  end if;
  update public.profiles set section_id = null, role = 'student'
   where id = p_user and section_id = p_section;
end $$;
grant execute on function public.remove_section_member(int, uuid) to authenticated;

create or replace function public.transfer_section_ownership(p_section int, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.sections
                  where id = p_section and created_by = auth.uid()) then
    raise exception 'Only the group owner can transfer ownership';
  end if;
  if not exists (select 1 from public.profiles
                  where id = p_user and section_id = p_section) then
    raise exception 'That student is not in this section';
  end if;
  update public.sections set created_by = p_user where id = p_section;
  update public.profiles set role = 'admin' where id = p_user;
end $$;
grant execute on function public.transfer_section_ownership(int, uuid) to authenticated;

-- ============================================================
-- 18. Achievement badges
-- ============================================================
create table if not exists public.badges (
  code text primary key,
  title text not null,
  description text not null,
  icon text not null default 'star',
  sort int not null default 0
);
insert into public.badges (code, title, description, icon, sort) values
  ('streak_7', 'First 7-Day Streak', 'Studied on seven days in a row.', 'fire', 1),
  ('attendance_100', 'Perfect Attendance', '100% attendance in a subject (min 10 classes).', 'check', 2),
  ('assignments_10', 'Deadline Keeper', 'Submitted ten assignments on time.', 'assignment', 3),
  ('top3_week', 'Top 3 This Week', 'Finished a week in the top three of the leaderboard.', 'trophy', 4)
on conflict (code) do update
  set title = excluded.title,
      description = excluded.description,
      icon = excluded.icon,
      sort = excluded.sort;

create table if not exists public.user_badges (
  user_id uuid not null references public.profiles(id) on delete cascade,
  badge_code text not null references public.badges(code) on delete cascade,
  unlocked_at timestamptz not null default now(),
  primary key (user_id, badge_code)
);
alter table public.user_badges enable row level security;

drop policy if exists "user_badges_read" on public.user_badges;
create policy "user_badges_read" on public.user_badges
  for select to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.profiles p
                where p.id = user_id and p.section_id = public.my_section())
  );

create or replace function public.award_badge(p_user uuid, p_code text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.user_badges (user_id, badge_code) values (p_user, p_code)
  on conflict do nothing;
end $$;

create or replace function public.check_streak_badge()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_days int;
begin
  if new.done = false then return new; end if;
  select count(distinct on_date) into v_days
    from public.completions
   where user_id = new.user_id and done and on_date > current_date - 7;
  if v_days >= 7 then perform public.award_badge(new.user_id, 'streak_7'); end if;
  return new;
end $$;
drop trigger if exists streak_badge on public.completions;
create trigger streak_badge after insert on public.completions
  for each row execute function public.check_streak_badge();

create or replace function public.check_attendance_badge()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_present int; v_absent int;
begin
  if new.status <> 'present' then return new; end if;
  select count(*) filter (where status = 'present'),
         count(*) filter (where status = 'absent')
    into v_present, v_absent
    from public.attendance
   where user_id = new.user_id and subject = new.subject;
  if v_present >= 10 and v_absent = 0 then
    perform public.award_badge(new.user_id, 'attendance_100');
  end if;
  return new;
end $$;
drop trigger if exists attendance_badge on public.attendance;
create trigger attendance_badge after insert or update on public.attendance
  for each row execute function public.check_attendance_badge();

create or replace function public.check_assignment_badge()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_count int;
begin
  select count(*) into v_count
    from public.submissions s
    join public.assignments a on a.id = s.assignment_id
   where s.user_id = new.user_id and s.submitted_at <= a.due_at;
  if v_count >= 10 then perform public.award_badge(new.user_id, 'assignments_10'); end if;
  return new;
end $$;
drop trigger if exists assignment_badge on public.submissions;
create trigger assignment_badge after insert on public.submissions
  for each row execute function public.check_assignment_badge();

-- Weekly rank can't be observed from a row trigger, so the app calls this
-- after loading the leaderboard. It only ever awards the caller.
create or replace function public.refresh_weekly_rank_badge()
returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_rank int;
begin
  if v_uid is null then return; end if;
  select count(*) + 1 into v_rank
    from (select user_id, sum(delta) pts
            from public.points_events
           where created_at > now() - interval '7 days'
           group by user_id) t
   where t.pts > coalesce((select sum(delta) from public.points_events
                            where user_id = v_uid
                              and created_at > now() - interval '7 days'), 0);
  if v_rank <= 3 then perform public.award_badge(v_uid, 'top3_week'); end if;
end $$;
grant execute on function public.refresh_weekly_rank_badge() to authenticated;

-- ============================================================
-- 19. Exam revision planner (per-student syllabus checklist)
-- ============================================================
create table if not exists public.exam_topics (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  done boolean not null default false,
  scheduled_entry_id uuid references public.timetable(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.exam_topics enable row level security;

drop policy if exists "exam_topics_own" on public.exam_topics;
create policy "exam_topics_own" on public.exam_topics
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ============================================================
-- 20. Semester archives (read-only history + reset)
-- ============================================================
create table if not exists public.semester_archives (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  section_id int references public.sections(id) on delete set null,
  label text not null default 'Semester',
  snapshot jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
alter table public.semester_archives enable row level security;

drop policy if exists "archives_own" on public.semester_archives;
create policy "archives_own" on public.semester_archives
  for select to authenticated using (user_id = auth.uid());

-- Archives the active semester, then clears the active tables. Section admins
-- also archive and clear their section's shared timetable, exams and assignments.
create or replace function public.archive_semester(p_label text default 'Semester')
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_section int;
  v_owner boolean;
  v_id uuid;
  v_snapshot jsonb;
begin
  if v_uid is null then raise exception 'Not signed in'; end if;
  select section_id into v_section from public.profiles where id = v_uid;
  select coalesce(bool_or(created_by = v_uid), false) into v_owner
    from public.sections where id = v_section;

  v_snapshot := jsonb_build_object(
    'timetable', coalesce((
      select jsonb_agg(to_jsonb(t)) from public.timetable t
       where t.owner_id = v_uid
          or (v_owner and t.is_shared and t.section_id = v_section)), '[]'::jsonb),
    'exams', coalesce((
      select jsonb_agg(to_jsonb(e)) from public.exams e
       where v_owner and e.section_id = v_section), '[]'::jsonb),
    'assignments', coalesce((
      select jsonb_agg(to_jsonb(a)) from public.assignments a
       where v_owner and a.section_id = v_section), '[]'::jsonb),
    'attendance', coalesce((
      select jsonb_agg(to_jsonb(a)) from public.attendance a
       where a.user_id = v_uid), '[]'::jsonb),
    'points', (select points from public.profiles where id = v_uid),
    'archived_at', now()
  );

  insert into public.semester_archives (user_id, section_id, label, snapshot)
  values (v_uid, v_section, coalesce(nullif(btrim(p_label), ''), 'Semester'), v_snapshot)
  returning id into v_id;

  -- Archiving clears the semester's rows but keeps lifetime points, so the
  -- delete triggers below must not claw back awards that were already earned.
  perform set_config('padhora.archiving', 'on', true);

  delete from public.attendance where user_id = v_uid;
  delete from public.timetable where owner_id = v_uid;
  if v_owner then
    delete from public.timetable where section_id = v_section and is_shared;
    delete from public.exams where section_id = v_section;
    delete from public.assignments where section_id = v_section;
  end if;
  return v_id;
end $$;
grant execute on function public.archive_semester(text) to authenticated;

-- ============================================================
-- 21. Push tokens (+ notification deep links)
-- ============================================================
alter table public.notifications add column if not exists link text not null default '';

create table if not exists public.user_push_tokens (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
alter table public.user_push_tokens enable row level security;

drop policy if exists "push_tokens_own" on public.user_push_tokens;
create policy "push_tokens_own" on public.user_push_tokens
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Chat mentions: notify section classmates mentioned as @Firstname.
create or replace function public.notify_message_mentions()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (user_id, title, body, kind, link)
  select p.id, 'You were mentioned', left(new.body, 120), 'mention', 'chat'
    from public.profiles p
   where p.section_id = new.section_id
     and p.id <> new.user_id
     and new.body ilike '%@' || split_part(p.name, ' ', 1) || '%';
  return new;
end $$;
drop trigger if exists message_mention_notify on public.messages;
create trigger message_mention_notify after insert on public.messages
  for each row execute function public.notify_message_mentions();

-- ============================================================
-- 21b. New chat message notifications
--      A message used to notify only the classmates mentioned in it, so a
--      normal chat message produced no notification and no push. Now every
--      new message notifies the other members of that group. Mentioned
--      students are skipped here because section 21 already tells them.
--
--      Push: keep the database webhook (Database → Webhooks → Insert on
--      public.notifications) that calls the send-push Edge Function. This
--      trigger only writes the row; the webhook delivers it to FCM.
-- ============================================================
create or replace function public.notify_new_message()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text;
  v_body text;
begin
  select name into v_name from public.profiles where id = new.user_id;
  v_body := case
    when btrim(coalesce(new.body, '')) <> '' then left(new.body, 160)
    else 'Sent a file · ' || coalesce(new.file_name, 'study material')
  end;

  insert into public.notifications (user_id, title, body, kind, link)
  select m.user_id,
         coalesce(v_name, 'A classmate') || ' in your section chat',
         v_body,
         'chat',
         'chat'
    from public.section_memberships m
   where m.section_id = new.section_id
     and m.user_id <> new.user_id
     -- Mentioned students get the sharper "You were mentioned" row only.
     and not exists (
       select 1 from public.profiles p
        where p.id = m.user_id
          and coalesce(new.body, '') ilike '%@' || split_part(p.name, ' ', 1) || '%'
     );
  return new;
end $$;
drop trigger if exists message_notify on public.messages;
create trigger message_notify after insert on public.messages
  for each row execute function public.notify_new_message();

-- ============================================================
-- 22. Point reversals on delete
--     Awards happen when a slot/assignment is completed, so deleting the
--     completed row has to take the points back. Otherwise a student can
--     finish a task, collect the points, delete it and repeat.
-- ============================================================

create or replace function public.on_timetable_delete()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_points int;
begin
  -- Semester archiving clears rows on purpose; lifetime points stay.
  if coalesce(current_setting('padhora.archiving', true), '') = 'on' then
    return old;
  end if;

  v_points := case when old.kind = 'study' then 10 else 8 end;

  perform public.award_points(
            c.user_id,
            -(v_points * c.n),
            'Removed a completed ' || coalesce(old.kind, 'study') || ' slot')
    from (
      select user_id, count(*)::int as n
        from public.completions
       where entry_id = old.id and done
       group by user_id
    ) c;
  return old;
end $$;

drop trigger if exists timetable_delete_points on public.timetable;
-- BEFORE DELETE sees the slot and its completions, so they can be reversed
-- before the cascade removes the completion rows.
create trigger timetable_delete_points before delete on public.timetable
  for each row execute function public.on_timetable_delete();

create or replace function public.on_assignment_delete()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('padhora.archiving', true), '') = 'on' then
    return old;
  end if;

  perform public.award_points(
            s.user_id,
            -case when s.submitted_at <= old.due_at then 25 else 5 end,
            'Removed assignment · ' || old.subject)
    from public.submissions s
   where s.assignment_id = old.id;
  return old;
end $$;

drop trigger if exists assignment_delete_points on public.assignments;
create trigger assignment_delete_points before delete on public.assignments
  for each row execute function public.on_assignment_delete();

-- ============================================================
-- 23. Many groups per student (join several, switch, leave)
--     profiles.section_id stays the *active* group that every
--     screen reads; section_memberships is the real membership
--     list. Joining never removes you from another group.
-- ============================================================
create table if not exists public.section_memberships (
  user_id uuid not null references public.profiles(id) on delete cascade,
  section_id int not null references public.sections(id) on delete cascade,
  role text not null default 'student' check (role in ('student', 'admin')),
  joined_at timestamptz not null default now(),
  primary key (user_id, section_id)
);
alter table public.section_memberships enable row level security;

-- You can see your own memberships; everything else goes through the RPCs.
drop policy if exists "memberships_read" on public.section_memberships;
create policy "memberships_read" on public.section_memberships
  for select to authenticated using (user_id = auth.uid());
revoke insert, update, delete on public.section_memberships from anon, authenticated;

-- Backfill memberships from the single-group profile column (idempotent).
insert into public.section_memberships (user_id, section_id, role, joined_at)
select p.id, p.section_id, coalesce(p.role, 'student'), p.created_at
  from public.profiles p
 where p.section_id is not null
on conflict (user_id, section_id) do nothing;

-- True when the signed-in student belongs to a group (used by the app RPCs).
create or replace function public.is_section_member(p_section int)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.section_memberships
     where user_id = auth.uid() and section_id = p_section
  );
$$;
grant execute on function public.is_section_member(int) to authenticated;

-- Creating a group never takes you out of the others.
create or replace function public.create_section(
  p_name text,
  p_branch text default '',
  p_year int default 1,
  p_description text default ''
) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_row public.sections;
begin
  if auth.uid() is null then
    raise exception 'Sign in to create a group';
  end if;
  if v_name = '' then
    raise exception 'Give your group a name';
  end if;

  insert into public.sections (name, branch, year, description, created_by)
  values (
    v_name,
    coalesce(nullif(btrim(p_branch), ''), 'General'),
    greatest(coalesce(p_year, 1), 1),
    btrim(coalesce(p_description, '')),
    auth.uid()
  )
  returning * into v_row;

  insert into public.section_memberships (user_id, section_id, role)
  values (auth.uid(), v_row.id, 'admin')
  on conflict (user_id, section_id) do update set role = 'admin';

  update public.profiles
     set section_id = v_row.id, role = 'admin'
   where id = auth.uid();

  return v_row.invite_code;
end $$;

-- Joining adds a membership and makes that group the active one.
-- Joining a group you already belong to simply switches to it.
create or replace function public.join_section(p_code text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_raw text := btrim(coalesce(p_code, ''));
  v_code text;
  v_row public.sections;
  v_role text;
begin
  if auth.uid() is null then
    raise exception 'Sign in to join a group';
  end if;

  -- Accept a bare code or an old invite link (...?code=ABC).
  v_code := upper(coalesce(
    nullif(substring(v_raw from 'code=([A-Za-z0-9_-]+)'), ''),
    nullif(substring(v_raw from '([A-Za-z0-9_-]+)\s*$'), ''),
    v_raw
  ));

  if v_code = '' then
    raise exception 'Enter the invite code from your group admin';
  end if;

  select * into v_row from public.sections where upper(invite_code) = v_code;
  if v_row.id is null then
    raise exception 'That invite code does not match any group';
  end if;

  v_role := case when v_row.created_by = auth.uid() then 'admin' else 'student' end;

  insert into public.section_memberships (user_id, section_id, role)
  values (auth.uid(), v_row.id, v_role)
  on conflict (user_id, section_id) do nothing;

  select role into v_role from public.section_memberships
   where user_id = auth.uid() and section_id = v_row.id;

  update public.profiles
     set section_id = v_row.id, role = v_role
   where id = auth.uid();

  return v_row.name;
end $$;

-- Leaving removes one membership. The group owner must transfer first.
create or replace function public.leave_section(p_section int)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_owner uuid;
  v_active int;
  v_next int;
  v_next_role text;
begin
  if v_uid is null then
    raise exception 'Sign in to leave a group';
  end if;

  select name, created_by into v_name, v_owner
    from public.sections where id = p_section;
  if v_name is null then
    raise exception 'Group not found';
  end if;
  if v_owner = v_uid then
    raise exception 'Transfer ownership before leaving this group';
  end if;

  delete from public.section_memberships
   where user_id = v_uid and section_id = p_section;
  if not found then
    raise exception 'You are not in this group';
  end if;

  select section_id into v_active from public.profiles where id = v_uid;
  if v_active = p_section then
    select m.section_id, m.role into v_next, v_next_role
      from public.section_memberships m
     where m.user_id = v_uid
     order by m.joined_at desc
     limit 1;
    update public.profiles
       set section_id = v_next,
           role = coalesce(v_next_role, 'student')
     where id = v_uid;
  end if;

  return v_name;
end $$;
grant execute on function public.leave_section(int) to authenticated;

-- Switch the active group. All group screens read profiles.section_id.
create or replace function public.switch_section(p_section int)
returns text
language plpgsql security definer set search_path = public as $$
declare v_name text; v_role text;
begin
  if auth.uid() is null then
    raise exception 'Sign in to switch groups';
  end if;
  select s.name into v_name from public.sections s where s.id = p_section;
  if v_name is null then
    raise exception 'Group not found';
  end if;
  select role into v_role from public.section_memberships
   where user_id = auth.uid() and section_id = p_section;
  if v_role is null then
    raise exception 'Join this group before switching to it';
  end if;
  update public.profiles
     set section_id = p_section, role = v_role
   where id = auth.uid();
  return v_name;
end $$;
grant execute on function public.switch_section(int) to authenticated;

-- Every group the student belongs to, for the "Your groups" list.
create or replace function public.my_groups()
returns table (
  id int,
  name text,
  branch text,
  year int,
  description text,
  invite_code text,
  role text,
  member_count bigint,
  is_active boolean
)
language sql stable security definer set search_path = public as $$
  select s.id, s.name, s.branch, s.year, s.description, s.invite_code,
         m.role,
         (select count(*) from public.section_memberships x where x.section_id = s.id),
         s.id = (select p.section_id from public.profiles p where p.id = auth.uid())
    from public.section_memberships m
    join public.sections s on s.id = m.section_id
   where m.user_id = auth.uid()
   order by (s.id = (select p.section_id from public.profiles p where p.id = auth.uid())) desc,
            m.joined_at desc;
$$;
grant execute on function public.my_groups() to authenticated;

-- Directory counts and badges now come from memberships.
create or replace function public.section_directory(p_query text default '')
returns table (
  id int,
  name text,
  branch text,
  year int,
  description text,
  invite_code text,
  member_count bigint,
  is_member boolean,
  is_admin boolean
)
language sql stable security definer set search_path = public as $$
  select s.id,
         s.name,
         s.branch,
         s.year,
         s.description,
         case when exists (select 1 from public.section_memberships m
                            where m.user_id = auth.uid() and m.section_id = s.id)
              then s.invite_code else '' end,
         (select count(*) from public.section_memberships m where m.section_id = s.id),
         exists (select 1 from public.section_memberships m
                  where m.user_id = auth.uid() and m.section_id = s.id),
         exists (select 1 from public.section_memberships m
                  where m.user_id = auth.uid() and m.section_id = s.id
                    and m.role = 'admin')
  from public.sections s
  where btrim(coalesce(p_query, '')) = ''
     or s.name ilike '%' || btrim(p_query) || '%'
     or s.branch ilike '%' || btrim(p_query) || '%'
  order by s.name
  limit 50;
$$;

create or replace function public.section_members(p_section int)
returns table (id uuid, name text, email text, role text, points int, joined_at timestamptz, is_me boolean)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.email, m.role, p.points, m.joined_at, p.id = auth.uid()
  from public.section_memberships m
  join public.profiles p on p.id = m.user_id
  where m.section_id = p_section
    and exists (select 1 from public.section_memberships me
                 where me.user_id = auth.uid() and me.section_id = p_section)
  order by (m.role = 'admin') desc, p.points desc, p.name;
$$;
grant execute on function public.section_members(int) to authenticated;

create or replace function public.set_member_role(p_section int, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  if p_role not in ('admin', 'student') then
    raise exception 'Role must be admin or student';
  end if;
  select created_by into v_owner from public.sections where id = p_section;
  if not exists (select 1 from public.section_memberships
                  where user_id = auth.uid() and section_id = p_section and role = 'admin') then
    raise exception 'Only a section admin can change roles';
  end if;
  if p_user = v_owner then
    raise exception 'The group owner keeps admin rights';
  end if;
  update public.section_memberships set role = p_role
   where user_id = p_user and section_id = p_section;
  -- Keep the active-group mirror in step when the target is viewing it.
  update public.profiles set role = p_role
   where id = p_user and section_id = p_section;
end $$;
grant execute on function public.set_member_role(int, uuid, text) to authenticated;

create or replace function public.remove_section_member(p_section int, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_owner uuid; v_next int; v_next_role text;
begin
  select created_by into v_owner from public.sections where id = p_section;
  if not exists (select 1 from public.section_memberships
                  where user_id = auth.uid() and section_id = p_section and role = 'admin') then
    raise exception 'Only a section admin can remove members';
  end if;
  if p_user = v_owner then
    raise exception 'Transfer ownership before removing the group owner';
  end if;

  delete from public.section_memberships
   where user_id = p_user and section_id = p_section;

  if exists (select 1 from public.profiles where id = p_user and section_id = p_section) then
    select m.section_id, m.role into v_next, v_next_role
      from public.section_memberships m
     where m.user_id = p_user
     order by m.joined_at desc
     limit 1;
    update public.profiles
       set section_id = v_next, role = coalesce(v_next_role, 'student')
     where id = p_user;
  end if;
end $$;
grant execute on function public.remove_section_member(int, uuid) to authenticated;

create or replace function public.transfer_section_ownership(p_section int, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.sections
                  where id = p_section and created_by = auth.uid()) then
    raise exception 'Only the group owner can transfer ownership';
  end if;
  if not exists (select 1 from public.section_memberships
                  where user_id = p_user and section_id = p_section) then
    raise exception 'That student is not in this section';
  end if;
  update public.sections set created_by = p_user where id = p_section;
  update public.section_memberships set role = 'admin'
   where user_id = p_user and section_id = p_section;
  update public.profiles set role = 'admin'
   where id = p_user and section_id = p_section;
end $$;
grant execute on function public.transfer_section_ownership(int, uuid) to authenticated;

-- Notifications go to every member of the group, not just the active one.
create or replace function public.notify_section(p_section int, p_title text, p_body text, p_kind text default 'section')
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (user_id, title, body, kind)
  select m.user_id, p_title, p_body, p_kind
    from public.section_memberships m
   where m.section_id = p_section;
end $$;

create or replace function public.notify_message_mentions()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications (user_id, title, body, kind, link)
  select p.id, 'You were mentioned', left(new.body, 120), 'mention', 'chat'
    from public.profiles p
    join public.section_memberships m on m.user_id = p.id
   where m.section_id = new.section_id
     and p.id <> new.user_id
     and new.body ilike '%@' || split_part(p.name, ' ', 1) || '%';
  return new;
end $$;

-- ============================================================
-- 24. Merged view across every group you belong to
--     Shared timetable slots, exams, assignments, resources,
--     upvotes and doubts are read from all your groups instead
--     of only the active one. The active group still decides
--     where new items are created and which chat is open.
-- ============================================================
create or replace function public.my_section_role(p_section int)
returns text language sql stable security definer set search_path = public as $$
  select role from public.section_memberships
   where user_id = auth.uid() and section_id = p_section;
$$;
grant execute on function public.my_section_role(int) to authenticated;

-- Shared timetable slots from every group; personal slots stay personal.
drop policy if exists "timetable_read" on public.timetable;
create policy "timetable_read" on public.timetable
  for select to authenticated using (
    owner_id = auth.uid()
    or (is_shared = true and public.is_section_member(section_id))
  );

drop policy if exists "timetable_insert" on public.timetable;
create policy "timetable_insert" on public.timetable
  for insert to authenticated with check (
    (is_shared = false and owner_id = auth.uid()
      and section_id is not distinct from public.my_section())
    or (is_shared = true and public.is_section_member(section_id)
      and public.my_section_role(section_id) = 'admin')
  );

drop policy if exists "timetable_update" on public.timetable;
create policy "timetable_update" on public.timetable
  for update to authenticated using (
    owner_id = auth.uid()
    or (is_shared = true and public.my_section_role(section_id) = 'admin')
  );

drop policy if exists "timetable_delete" on public.timetable;
create policy "timetable_delete" on public.timetable
  for delete to authenticated using (
    owner_id = auth.uid()
    or (is_shared = true and public.my_section_role(section_id) = 'admin')
  );

-- Exams from every group; the author or that group's admin may change one.
drop policy if exists "exams_read" on public.exams;
create policy "exams_read" on public.exams
  for select to authenticated using (public.is_section_member(section_id));

drop policy if exists "exams_write" on public.exams;
create policy "exams_write" on public.exams for insert to authenticated
  with check (public.is_section_member(section_id));

drop policy if exists "exams_update" on public.exams;
create policy "exams_update" on public.exams for update to authenticated
  using (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'))
  with check (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'));

drop policy if exists "exams_delete" on public.exams;
create policy "exams_delete" on public.exams for delete to authenticated
  using (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'));

-- Assignments from every group.
drop policy if exists "assignments_read" on public.assignments;
create policy "assignments_read" on public.assignments
  for select to authenticated using (public.is_section_member(section_id));

drop policy if exists "assignments_write" on public.assignments;
create policy "assignments_write" on public.assignments for insert to authenticated
  with check (public.is_section_member(section_id));

drop policy if exists "assignments_update" on public.assignments;
create policy "assignments_update" on public.assignments for update to authenticated
  using (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'))
  with check (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'));

drop policy if exists "assignments_delete" on public.assignments;
create policy "assignments_delete" on public.assignments for delete to authenticated
  using (public.is_section_member(section_id)
    and (created_by = auth.uid() or public.my_section_role(section_id) = 'admin'));

-- Resources and their upvotes from every group.
drop policy if exists "resources_read" on public.resources;
create policy "resources_read" on public.resources
  for select to authenticated using (public.is_section_member(section_id));

drop policy if exists "resources_insert" on public.resources;
create policy "resources_insert" on public.resources
  for insert to authenticated with check (
    public.is_section_member(section_id) and uploaded_by = auth.uid()
  );

drop policy if exists "resources_delete" on public.resources;
create policy "resources_delete" on public.resources
  for delete to authenticated using (
    uploaded_by = auth.uid()
    or public.my_section_role(section_id) = 'admin'
  );

drop policy if exists "resource_upvotes_read" on public.resource_upvotes;
create policy "resource_upvotes_read" on public.resource_upvotes
  for select to authenticated using (
    exists (select 1 from public.resources r
             where r.id = resource_id and public.is_section_member(r.section_id))
  );

drop policy if exists "resource_upvotes_write" on public.resource_upvotes;
create policy "resource_upvotes_write" on public.resource_upvotes
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.resources r
                 where r.id = resource_id and public.is_section_member(r.section_id))
  );

drop policy if exists "resource_upvotes_delete" on public.resource_upvotes;
create policy "resource_upvotes_delete" on public.resource_upvotes
  for delete to authenticated using (user_id = auth.uid());

-- Doubts and answers from every group.
drop policy if exists "doubts_read" on public.doubts;
create policy "doubts_read" on public.doubts
  for select to authenticated using (public.is_section_member(section_id));

drop policy if exists "doubts_insert" on public.doubts;
create policy "doubts_insert" on public.doubts
  for insert to authenticated with check (
    public.is_section_member(section_id) and user_id = auth.uid()
  );

drop policy if exists "doubts_update" on public.doubts;
create policy "doubts_update" on public.doubts
  for update to authenticated using (
    public.is_section_member(section_id)
    and (user_id = auth.uid() or public.my_section_role(section_id) = 'admin')
  ) with check (public.is_section_member(section_id));

drop policy if exists "doubts_delete" on public.doubts;
create policy "doubts_delete" on public.doubts
  for delete to authenticated using (
    user_id = auth.uid()
    or public.my_section_role(section_id) = 'admin'
  );

drop policy if exists "doubt_answers_read" on public.doubt_answers;
create policy "doubt_answers_read" on public.doubt_answers
  for select to authenticated using (
    exists (select 1 from public.doubts d
             where d.id = doubt_id and public.is_section_member(d.section_id))
  );

drop policy if exists "doubt_answers_insert" on public.doubt_answers;
create policy "doubt_answers_insert" on public.doubt_answers
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.doubts d
                 where d.id = doubt_id and public.is_section_member(d.section_id))
  );

drop policy if exists "doubt_answers_delete" on public.doubt_answers;
create policy "doubt_answers_delete" on public.doubt_answers
  for delete to authenticated using (
    user_id = auth.uid()
    or exists (select 1 from public.doubts d
                where d.id = doubt_id
                  and public.my_section_role(d.section_id) = 'admin')
  );

-- Accepting an answer must respect the role in the doubt's own group.
create or replace function public.accept_doubt_answer(p_doubt uuid, p_answer uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_author uuid; v_section int; v_answer_author uuid; v_title text;
begin
  select user_id, section_id, title into v_author, v_section, v_title
    from public.doubts where id = p_doubt;
  if v_author is null then raise exception 'Doubt not found'; end if;
  if v_author <> auth.uid()
     and coalesce(public.my_section_role(v_section), '') <> 'admin' then
    raise exception 'Only the author or a section admin can accept an answer';
  end if;
  if not exists (select 1 from public.doubt_answers where id = p_answer and doubt_id = p_doubt) then
    raise exception 'That answer does not belong to this doubt';
  end if;
  update public.doubts set accepted_answer_id = p_answer where id = p_doubt;
  select user_id into v_answer_author from public.doubt_answers where id = p_answer;
  if v_answer_author is not null and v_answer_author <> auth.uid() then
    insert into public.notifications (user_id, title, body, kind, link)
    values (v_answer_author, 'Your answer was accepted', left(coalesce(v_title, ''), 120),
            'doubt', 'doubt:' || p_doubt);
  end if;
end $$;
grant execute on function public.accept_doubt_answer(uuid, uuid) to authenticated;

-- Section 25 below replaces the earlier chat policies so that every group you
-- belong to can be opened from the chat tab, not only the active one.

-- ===============================================================
-- 25. Chat in every group you belong to
-- ===============================================================
-- The app now shows a group switcher on the chat tab, so a student in two
-- groups can read and post in both without changing the active group. Reading
-- and writing stay limited to groups you are a member of. my_section() is kept
-- as a fallback for rows from a database that predates section_memberships.
drop policy if exists "messages_read" on public.messages;
create policy "messages_read" on public.messages for select to authenticated
  using (
    public.is_section_member(section_id) or section_id = public.my_section()
  );

drop policy if exists "messages_insert" on public.messages;
create policy "messages_insert" on public.messages for insert to authenticated
  with check (
    user_id = auth.uid()
    and (public.is_section_member(section_id) or section_id = public.my_section())
  );

drop policy if exists "messages_delete" on public.messages;
create policy "messages_delete" on public.messages for delete to authenticated
  using (
    user_id = auth.uid()
    or (
      public.is_section_member(section_id)
      and public.my_section_role(section_id) = 'admin'
    )
    or (section_id = public.my_section() and public.my_role() = 'admin')
  );

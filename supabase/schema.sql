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
  created_at timestamptz not null default now(),
  check (end_min > start_min)
);

-- Older databases had a required section: personal slots are allowed now.
alter table public.timetable alter column section_id drop not null;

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

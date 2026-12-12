-- Direct tracker start (employee picks a project), priority release requests
-- and a 5-minute per-employee cooldown after releasing a tracker.
--
-- Replaces the old admin-approval / 5-minute-reservation flow:
--   * no pending tracker_requests are created any more;
--   * no reservation is created when a holder accepts a request;
--   * starting is race-safe and direct.
-- Idempotent: safe to re-run.

-- 1. Projects --------------------------------------------------------------
create table if not exists public.tracker_projects (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create unique index if not exists tracker_projects_name_unique
  on public.tracker_projects (lower(name));

alter table public.tracker_projects enable row level security;

drop policy if exists tracker_projects_read on public.tracker_projects;
create policy tracker_projects_read on public.tracker_projects
  for select to authenticated
  using (is_active or public.tracker_is_admin());

revoke insert, update, delete on public.tracker_projects
  from anon, authenticated;
grant select on public.tracker_projects to authenticated;

-- Starter list from the approved design. Admin can change it later.
insert into public.tracker_projects (name) values
  ('Site Survey'),
  ('Delivery Route Check'),
  ('Inventory Count'),
  ('Client Visit'),
  ('Warehouse Audit'),
  ('Field Inspection')
on conflict do nothing;

-- 2. Sessions store the project used --------------------------------------
alter table public.tracker_sessions
  add column if not exists project_id uuid
    references public.tracker_projects(id),
  add column if not exists project_name text;

-- 3. Employee feed carries the project and the real start time -------------
alter table public.tracker_employee_status
  add column if not exists project_name text,
  add column if not exists started_at timestamptz;

create or replace function public.tracker_sync_employee_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_project text;
  v_start timestamptz;
begin
  select s.project_name, s.start_time
  into v_project, v_start
  from public.tracker_sessions s
  where s.tracker_id = new.id
    and s.status = 'active'
  order by s.start_time desc
  limit 1;

  insert into public.tracker_employee_status(
    id, tracker_code, status, project_name, started_at
  )
  values (
    new.id,
    new.tracker_id,
    case when new.status = 'available' then 'available' else 'inUse' end,
    v_project,
    v_start
  )
  on conflict (id) do update
  set tracker_code = excluded.tracker_code,
      status = excluded.status,
      project_name = excluded.project_name,
      started_at = excluded.started_at;
  return new;
end;
$$;

drop trigger if exists tracker_sync_employee_status on public.asset_trackers;
create trigger tracker_sync_employee_status
  after insert or update of tracker_id, status on public.asset_trackers
  for each row execute function public.tracker_sync_employee_status();

-- Backfill the feed from the live sessions.
update public.tracker_employee_status f
set project_name = s.project_name,
    started_at = s.start_time
from public.tracker_sessions s
where s.tracker_id = f.id
  and s.status = 'active';

update public.tracker_employee_status f
set status = 'available',
    project_name = null,
    started_at = null
where not exists (
  select 1 from public.tracker_sessions s
  where s.tracker_id = f.id and s.status = 'active'
)
and f.status <> 'available';

-- 4. Priority on want-requests --------------------------------------------
alter table public.tracker_want_requests
  add column if not exists priority text not null default 'Medium';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'tracker_want_requests_priority_check'
      and conrelid = 'public.tracker_want_requests'::regclass
  ) then
    alter table public.tracker_want_requests
      add constraint tracker_want_requests_priority_check
      check (priority in ('High', 'Medium', 'Low'));
  end if;
end
$$;

-- 5. Remove the old approval / reservation path ---------------------------
-- Pending approval requests would leave their trackers in the 'requested'
-- state, where nobody could start them. Release them first.
update public.tracker_requests
set status = 'rejected',
    decided_at = now()
where status = 'pending';

update public.asset_trackers
set status = 'available'
where status = 'requested';

revoke execute on function public.tracker_request_asset(
  uuid, text, timestamptz, timestamptz
) from authenticated;
revoke execute on function public.tracker_decide_request(uuid, boolean)
  from authenticated;

delete from public.tracker_reservations;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('expire-tracker-reservations');
  end if;
exception
  when others then
    null;
end
$$;

-- 6. Direct start ---------------------------------------------------------
create or replace function public.tracker_start_session(
  p_tracker_id uuid,
  p_project_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tracker public.asset_trackers%rowtype;
  v_project public.tracker_projects%rowtype;
  v_session_id uuid;
  v_last_release timestamptz;
  v_wait_seconds integer;
begin
  if v_uid is null then
    raise exception 'Sign in is required';
  end if;
  if not exists (
    select 1 from public.tracker_users
    where auth_user_id = v_uid and role = 'employee' and is_active
  ) then
    raise exception 'Active employee profile required';
  end if;

  select * into v_project
  from public.tracker_projects
  where id = p_project_id and is_active;
  if not found then
    raise exception 'Select a valid project';
  end if;

  -- One start at a time per employee, then lock the tracker. The unique
  -- indexes stay as the final guard.
  perform pg_advisory_xact_lock(
    hashtextextended('tracker-start:' || v_uid::text, 0)
  );

  select * into v_tracker
  from public.asset_trackers
  where id = p_tracker_id
  for update;

  if not found then
    raise exception 'Tracker not found';
  end if;
  if v_tracker.status <> 'available'
    or exists (
      select 1 from public.tracker_sessions
      where tracker_id = v_tracker.id and status = 'active'
    ) then
    raise exception 'This tracker is no longer available';
  end if;
  if exists (
    select 1 from public.tracker_sessions
    where employee_id = v_uid and status = 'active'
  ) then
    raise exception 'You are already using a tracker';
  end if;

  -- 5-minute cooldown for the same employee on the same tracker.
  select max(end_time) into v_last_release
  from public.tracker_sessions
  where employee_id = v_uid
    and tracker_id = v_tracker.id
    and status = 'finished'
    and end_time is not null;

  if v_last_release is not null
    and v_last_release > now() - interval '5 minutes' then
    v_wait_seconds := ceil(
      extract(epoch from (v_last_release + interval '5 minutes' - now()))
    )::integer;
    raise exception
      'You released this tracker less than 5 minutes ago. Wait % seconds.',
      v_wait_seconds;
  end if;

  insert into public.tracker_sessions(
    employee_id, tracker_id, project_id, project_name,
    start_time, last_confirmed_at, status
  ) values (
    v_uid, v_tracker.id, v_project.id, v_project.name,
    now(), now(), 'active'
  )
  returning id into v_session_id;

  update public.asset_trackers
  set status = 'inUse',
      assigned_to_employee_id = v_uid,
      session_start_time = now(),
      last_confirmation_time = now()
  where id = v_tracker.id;

  -- If this employee had asked for the tracker, that request is done.
  update public.tracker_want_requests
  set status = 'cancelled',
      decided_at = now()
  where requester_id = v_uid
    and tracker_id = v_tracker.id
    and status = 'pending';

  return v_session_id;
end;
$$;

-- 7. Stop own session -----------------------------------------------------
create or replace function public.tracker_stop_session(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session public.tracker_sessions%rowtype;
  v_tracker public.asset_trackers%rowtype;
begin
  if v_uid is null then
    raise exception 'Sign in is required';
  end if;

  select * into v_session
  from public.tracker_sessions
  where id = p_session_id
  for update;
  if not found or v_session.status <> 'active' then
    raise exception 'Active session not found';
  end if;
  if v_session.employee_id <> v_uid then
    raise exception 'Not allowed to stop this session';
  end if;

  select * into v_tracker
  from public.asset_trackers
  where id = v_session.tracker_id
  for update;

  update public.tracker_sessions
  set status = 'finished',
      end_time = now()
  where id = v_session.id;

  update public.asset_trackers
  set status = 'available',
      assigned_to_employee_id = null,
      session_start_time = null,
      last_confirmation_time = null
  where id = v_session.tracker_id;

  -- A pending request for a tracker that is now free is stale.
  update public.tracker_want_requests
  set status = 'cancelled',
      decided_at = now()
  where tracker_id = v_session.tracker_id
    and status = 'pending';
end;
$$;

-- 8. Request the tracker from its holder (with priority) ------------------
drop function if exists public.tracker_request_holder(uuid);

create or replace function public.tracker_request_holder(
  p_tracker_id uuid,
  p_priority text default 'Medium'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tracker public.asset_trackers%rowtype;
  v_name text;
  v_priority text := coalesce(nullif(trim(p_priority), ''), 'Medium');
  v_request_id uuid;
begin
  if v_uid is null then
    raise exception 'Sign in is required';
  end if;
  if v_priority not in ('High', 'Medium', 'Low') then
    raise exception 'Priority must be High, Medium or Low';
  end if;
  if not exists (
    select 1 from public.tracker_users
    where auth_user_id = v_uid and role = 'employee' and is_active
  ) then
    raise exception 'Active employee profile required';
  end if;
  if exists (
    select 1 from public.tracker_sessions
    where employee_id = v_uid and status = 'active'
  ) then
    raise exception 'You already have an active tracker session';
  end if;

  select * into v_tracker
  from public.asset_trackers
  where id = p_tracker_id
  for update;

  if not found then
    raise exception 'Tracker not found';
  end if;
  if v_tracker.status not in ('inUse', 'pendingConfirmation')
    or v_tracker.assigned_to_employee_id is null then
    raise exception 'This tracker is not currently in use';
  end if;
  if v_tracker.assigned_to_employee_id = v_uid then
    raise exception 'You are already using this tracker';
  end if;
  if exists (
    select 1 from public.tracker_want_requests
    where requester_id = v_uid
      and tracker_id = p_tracker_id
      and status = 'pending'
  ) then
    raise exception 'You already requested this tracker';
  end if;

  select name into v_name
  from public.tracker_users
  where auth_user_id = v_uid and is_active;

  insert into public.tracker_want_requests(
    tracker_id, tracker_code, requester_id, requester_name,
    holder_id, priority
  ) values (
    v_tracker.id,
    v_tracker.tracker_id,
    v_uid,
    coalesce(v_name, 'An employee'),
    v_tracker.assigned_to_employee_id,
    v_priority
  )
  returning id into v_request_id;

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  ) values (
    v_tracker.assigned_to_employee_id,
    'Request for your tracker',
    coalesce(v_name, 'An employee') || ' wants to use ' ||
      v_tracker.tracker_id || ' (' || v_priority ||
      ' priority). Accept to release it, or reject to keep using it.',
    'want_request',
    v_tracker.id
  );

  return v_request_id;
exception
  when unique_violation then
    raise exception 'You already requested this tracker';
end;
$$;

-- 9. Holder accepts (release) or rejects ----------------------------------
create or replace function public.tracker_decide_want_request(
  p_request_id uuid,
  p_accept boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.tracker_want_requests%rowtype;
  v_tracker public.asset_trackers%rowtype;
  v_other record;
begin
  if v_uid is null or not public.tracker_is_active_user() then
    raise exception 'Sign in is required';
  end if;

  select * into v_req
  from public.tracker_want_requests
  where id = p_request_id
  for update;

  if not found or v_req.status <> 'pending' then
    raise exception 'Request is no longer pending';
  end if;
  if v_req.holder_id <> v_uid then
    raise exception 'Not allowed to decide this request';
  end if;

  select * into v_tracker
  from public.asset_trackers
  where id = v_req.tracker_id
  for update;

  if not found then
    raise exception 'Tracker not found';
  end if;

  if p_accept then
    if v_tracker.status not in ('inUse', 'pendingConfirmation')
      or v_tracker.assigned_to_employee_id <> v_uid then
      raise exception 'You are no longer using this tracker';
    end if;

    -- End the holder's session (this starts their 5-minute cooldown).
    update public.tracker_sessions
    set status = 'finished',
        end_time = now()
    where tracker_id = v_req.tracker_id
      and employee_id = v_uid
      and status = 'active';

    update public.asset_trackers
    set status = 'available',
        assigned_to_employee_id = null,
        session_start_time = null,
        last_confirmation_time = null
    where id = v_req.tracker_id;

    update public.tracker_want_requests
    set status = 'accepted',
        decided_at = now()
    where id = v_req.id;

    -- Everyone else waiting for the same tracker is closed.
    for v_other in
      select id, requester_id, tracker_code
      from public.tracker_want_requests
      where tracker_id = v_req.tracker_id
        and status = 'pending'
        and id <> v_req.id
    loop
      update public.tracker_want_requests
      set status = 'expired',
          decided_at = now()
      where id = v_other.id;

      insert into public.tracker_notifications(
        user_id, title, body, type, related_tracker_id
      ) values (
        v_other.requester_id,
        'Tracker request closed',
        'The employee using ' || v_other.tracker_code ||
          ' accepted another request. You can request it again later.',
        'want_closed',
        v_req.tracker_id
      );
    end loop;

    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_req.requester_id,
      'Tracker request accepted',
      'Your request for ' || v_req.tracker_code ||
        ' was accepted. Open Trackers and press Play to start it.',
      'want_accept',
      v_req.tracker_id
    );
  else
    update public.tracker_want_requests
    set status = 'rejected',
        decided_at = now()
    where id = v_req.id;

    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_req.requester_id,
      'Tracker request declined',
      'The employee using ' || v_req.tracker_code ||
        ' is still using it. You can request it again later.',
      'want_reject',
      v_req.tracker_id
    );
  end if;
end;
$$;

-- 10. Admin project management (RPCs only; direct writes stay revoked) -----
create or replace function public.tracker_add_project(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_id uuid;
begin
  if not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;
  if v_name = '' then
    raise exception 'Project name is required';
  end if;

  insert into public.tracker_projects(name)
  values (v_name)
  returning id into v_id;

  return v_id;
exception
  when unique_violation then
    raise exception 'That project already exists';
end;
$$;

create or replace function public.tracker_set_project_active(
  p_project_id uuid,
  p_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;

  update public.tracker_projects
  set is_active = p_active
  where id = p_project_id;

  if not found then
    raise exception 'Project not found';
  end if;
end;
$$;

-- 11. Grants --------------------------------------------------------------
revoke all on function public.tracker_start_session(uuid, uuid)
  from public, anon;
revoke all on function public.tracker_stop_session(uuid)
  from public, anon;
revoke all on function public.tracker_request_holder(uuid, text)
  from public, anon;
revoke all on function public.tracker_decide_want_request(uuid, boolean)
  from public, anon;
revoke all on function public.tracker_add_project(text)
  from public, anon;
revoke all on function public.tracker_set_project_active(uuid, boolean)
  from public, anon;

grant execute on function public.tracker_start_session(uuid, uuid)
  to authenticated;
grant execute on function public.tracker_stop_session(uuid)
  to authenticated;
grant execute on function public.tracker_request_holder(uuid, text)
  to authenticated;
grant execute on function public.tracker_decide_want_request(uuid, boolean)
  to authenticated;
grant execute on function public.tracker_add_project(text)
  to authenticated;
grant execute on function public.tracker_set_project_active(uuid, boolean)
  to authenticated;

-- 12. Realtime ------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
    and not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'tracker_projects'
    ) then
    alter publication supabase_realtime
      add table public.tracker_projects;
  end if;
end
$$;

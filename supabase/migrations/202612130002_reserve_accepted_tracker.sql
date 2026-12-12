-- Reserve an accepted tracker for the employee who asked for it.
-- When a holder accepts a request, the tracker frees up but stays reserved
-- for the requester for five minutes. Only that employee can start it in
-- that window. The holder sees the same five minutes as their cooldown.

alter table public.asset_trackers
  add column if not exists reserved_for_employee_id uuid;
alter table public.asset_trackers
  add column if not exists reserved_until timestamptz;

alter table public.tracker_employee_status
  add column if not exists reserved_for_employee_id uuid;

-- The feed row now carries the reservation, so both phones can show the
-- same countdown without extra reads.
create or replace function public.tracker_sync_employee_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_task text;
begin
  if new.status = 'available' then
    v_task := null;
  else
    select r.purpose into v_task
    from public.tracker_requests r
    where r.tracker_id = new.id
      and r.employee_id = new.assigned_to_employee_id
      and r.status = 'approved'
    order by r.decided_at desc nulls last, r.requested_at desc
    limit 1;
  end if;

  insert into public.tracker_employee_status(
    id, tracker_code, status, task_name, reserved_until,
    reserved_for_employee_id
  ) values (
    new.id,
    new.tracker_id,
    case when new.status = 'available' then 'available' else 'inUse' end,
    v_task,
    new.reserved_until,
    new.reserved_for_employee_id
  )
  on conflict (id) do update
  set tracker_code = excluded.tracker_code,
      status = excluded.status,
      task_name = excluded.task_name,
      reserved_until = excluded.reserved_until,
      reserved_for_employee_id = excluded.reserved_for_employee_id;
  return new;
end;
$$;

drop trigger if exists tracker_sync_employee_status on public.asset_trackers;
create trigger tracker_sync_employee_status
  after insert or update of
    tracker_id, status, assigned_to_employee_id, reserved_until,
    reserved_for_employee_id
  on public.asset_trackers
  for each row execute function public.tracker_sync_employee_status();

-- A tracker that is not free carries no reservation.
create or replace function public.tracker_clear_reservation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status is distinct from 'available' then
    new.reserved_for_employee_id := null;
    new.reserved_until := null;
  end if;
  return new;
end;
$$;

drop trigger if exists tracker_clear_reservation on public.asset_trackers;
create trigger tracker_clear_reservation
  before update of status on public.asset_trackers
  for each row execute function public.tracker_clear_reservation();

-- 1. Start: honour the reservation ----------------------------------------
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

  -- An accepted request holds the tracker for its requester for 5 minutes.
  if v_tracker.reserved_until is not null
    and v_tracker.reserved_until > now()
    and v_tracker.reserved_for_employee_id is not null
    and v_tracker.reserved_for_employee_id <> v_uid then
    v_wait_seconds := ceil(
      extract(epoch from (v_tracker.reserved_until - now()))
    )::integer;
    raise exception
      'This tracker is reserved for another employee for % seconds.',
      v_wait_seconds;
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
      last_confirmation_time = now(),
      reserved_for_employee_id = null,
      reserved_until = null
  where id = v_tracker.id;

  update public.tracker_want_requests
  set status = 'cancelled',
      decided_at = now()
  where requester_id = v_uid
    and tracker_id = v_tracker.id
    and status = 'pending';

  return v_session_id;
end;
$$;

-- 2. Stop own session: no reservation survives a release ------------------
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
      last_confirmation_time = null,
      reserved_for_employee_id = null,
      reserved_until = null
  where id = v_session.tracker_id;

  update public.tracker_want_requests
  set status = 'cancelled',
      decided_at = now()
  where tracker_id = v_session.tracker_id
    and status = 'pending';
end;
$$;

-- 3. Holder answers the request: accepting reserves it for the requester ---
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

    -- End the holder's session. This starts their 5-minute cooldown.
    update public.tracker_sessions
    set status = 'finished',
        end_time = now()
    where tracker_id = v_req.tracker_id
      and employee_id = v_uid
      and status = 'active';

    -- The tracker is free, but held for the requester for the same five
    -- minutes. Both countdowns start from this one timestamp.
    update public.asset_trackers
    set status = 'available',
        assigned_to_employee_id = null,
        session_start_time = null,
        last_confirmation_time = null,
        reserved_for_employee_id = v_req.requester_id,
        reserved_until = now() + interval '5 minutes'
    where id = v_req.tracker_id;

    update public.tracker_want_requests
    set status = 'accepted',
        decided_at = now()
    where id = v_req.id;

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
        ' was accepted. It is held for you for 5 minutes. Open Trackers ' ||
        'and press Play to start it.',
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

revoke all on function public.tracker_sync_employee_status()
  from public, anon, authenticated;
revoke all on function public.tracker_clear_reservation()
  from public, anon, authenticated;

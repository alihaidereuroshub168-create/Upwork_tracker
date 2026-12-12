-- "Request for release" flow + 5-minute reservation for the requesting
-- employee. Everything is server-enforced here:
--   * one pending want-request per employee per tracker;
--   * the holder (only) accepts/rejects;
--   * accepting ends the holder's session and reserves the tracker for the
--     requester for exactly 5 minutes;
--   * only the reserver may request that tracker during the window;
--   * expired reservations are ignored (and swept by pg_cron);
--   * notifications are written to tracker_notifications, which the
--     existing push webhook delivers through FCM.
-- Idempotent: safe to re-run.
create table if not exists public.tracker_want_requests (
  id uuid primary key default gen_random_uuid(),
  tracker_id uuid not null references public.asset_trackers(id) on delete cascade,
  tracker_code text not null,
  requester_id uuid not null references public.tracker_users(auth_user_id) on delete cascade,
  requester_name text not null,
  holder_id uuid not null references public.tracker_users(auth_user_id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'rejected', 'expired', 'cancelled')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  expires_at timestamptz
);

create unique index if not exists tracker_want_requests_one_pending_per_employee
  on public.tracker_want_requests(requester_id, tracker_id)
  where status = 'pending';

create index if not exists tracker_want_requests_holder_pending
  on public.tracker_want_requests(holder_id)
  where status = 'pending';

create table if not exists public.tracker_reservations (
  tracker_id uuid primary key references public.asset_trackers(id) on delete cascade,
  requester_id uuid not null references public.tracker_users(auth_user_id) on delete cascade,
  want_request_id uuid references public.tracker_want_requests(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);

create index if not exists tracker_reservations_requester
  on public.tracker_reservations(requester_id);

alter table public.tracker_want_requests enable row level security;
alter table public.tracker_reservations enable row level security;

drop policy if exists tracker_want_requests_read on public.tracker_want_requests;
create policy tracker_want_requests_read on public.tracker_want_requests
  for select to authenticated using (
    requester_id = (select auth.uid())
    or holder_id = (select auth.uid())
    or public.tracker_is_admin()
  );

drop policy if exists tracker_reservations_read on public.tracker_reservations;
create policy tracker_reservations_read on public.tracker_reservations
  for select to authenticated using (
    requester_id = (select auth.uid())
    or public.tracker_is_admin()
  );

grant select on public.tracker_want_requests, public.tracker_reservations
  to authenticated;
revoke insert, update, delete on public.tracker_want_requests,
  public.tracker_reservations from anon, authenticated;

-- Keep the employee feed's reserved_until in sync with the reservation.
create or replace function public.tracker_sync_reservation_feed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tracker_id uuid;
begin
  if tg_op = 'DELETE' then
    v_tracker_id := old.tracker_id;
  else
    v_tracker_id := new.tracker_id;
  end if;

  update public.tracker_employee_status
  set reserved_until = case
    when tg_op = 'DELETE' then null
    else new.expires_at
  end
  where id = v_tracker_id;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists tracker_reservations_sync_feed
  on public.tracker_reservations;
create trigger tracker_reservations_sync_feed
  after insert or update of expires_at or delete
  on public.tracker_reservations
  for each row execute function public.tracker_sync_reservation_feed();

-- Clears expired reservations, notifies the requester, and closes the
-- accepted want-request. Called by pg_cron once a minute and by the
-- request RPC so an expired window is never treated as active.
create or replace function public.tracker_expire_reservations()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row record;
  v_count integer := 0;
begin
  for v_row in
    select r.tracker_id,
           r.requester_id,
           r.want_request_id,
           a.tracker_id as tracker_code
    from public.tracker_reservations r
    join public.asset_trackers a on a.id = r.tracker_id
    where r.expires_at <= now()
    for update of r
  loop
    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_row.requester_id,
      'Reservation expired',
      'Your 5-minute reservation for ' || v_row.tracker_code ||
        ' ended. The tracker is available to everyone again.',
      'reservation_expired',
      v_row.tracker_id
    );

    if v_row.want_request_id is not null then
      update public.tracker_want_requests
      set status = 'expired',
          decided_at = coalesce(decided_at, now())
      where id = v_row.want_request_id
        and status = 'accepted';
    end if;

    delete from public.tracker_reservations
    where tracker_id = v_row.tracker_id;

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function public.tracker_expire_reservations()
  from public, anon, authenticated;

do $do$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'expire-tracker-reservations',
      '* * * * *',
      'select public.tracker_expire_reservations()'
    );
  end if;
end
$do$;

-- Employee asks the current holder to release a tracker.
create or replace function public.tracker_request_holder(p_tracker_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tracker public.asset_trackers%rowtype;
  v_name text;
  v_request_id uuid;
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
  if exists (
    select 1 from public.tracker_sessions
    where employee_id = v_uid and status = 'active'
  ) then
    raise exception 'You already have an active tracker session';
  end if;
  if exists (
    select 1 from public.tracker_requests
    where employee_id = v_uid and status = 'pending'
  ) then
    raise exception 'You already have a pending tracker request';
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
    tracker_id, tracker_code, requester_id, requester_name, holder_id
  ) values (
    v_tracker.id,
    v_tracker.tracker_id,
    v_uid,
    coalesce(v_name, 'An employee'),
    v_tracker.assigned_to_employee_id
  )
  returning id into v_request_id;

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  ) values (
    v_tracker.assigned_to_employee_id,
    'Request for your tracker',
    coalesce(v_name, 'An employee') || ' wants to use ' ||
      v_tracker.tracker_id ||
      '. Accept to release it for 5 minutes, or reject to keep using it.',
    'want_request',
    v_tracker.id
  );

  return v_request_id;
exception
  when unique_violation then
    raise exception 'You already requested this tracker';
end;
$$;

-- Holder accepts (release + 5-minute reservation) or rejects.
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
  v_expires timestamptz;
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

    -- End the holder's session and free the tracker.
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

    -- Reserve it for the requester for exactly five minutes.
    delete from public.tracker_reservations
    where tracker_id = v_req.tracker_id;

    v_expires := now() + interval '5 minutes';
    insert into public.tracker_reservations(
      tracker_id, requester_id, want_request_id, expires_at
    ) values (
      v_req.tracker_id, v_req.requester_id, v_req.id, v_expires
    );

    update public.tracker_want_requests
    set status = 'accepted',
        decided_at = now(),
        expires_at = v_expires
    where id = v_req.id;

    -- Other people waiting for the same tracker can no longer get it.
    update public.tracker_want_requests
    set status = 'expired',
        decided_at = now()
    where tracker_id = v_req.tracker_id
      and status = 'pending'
      and id <> v_req.id;

    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_req.requester_id,
      'Tracker request accepted',
      'Your request for ' || v_req.tracker_code ||
        ' was accepted. It is reserved for you for 5 minutes — add your task and submit.',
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

-- Request a tracker (task name required), honoring the reservation window.
create or replace function public.tracker_request_asset(
  p_tracker_id uuid, p_purpose text, p_from timestamptz, p_to timestamptz
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tracker public.asset_trackers%rowtype;
  v_name text;
  v_request_id uuid;
  v_res_requester uuid;
  v_res_expires timestamptz;
begin
  if v_uid is null then raise exception 'Sign in is required'; end if;
  if p_to < p_from then raise exception 'End time must be after start time'; end if;
  if coalesce(trim(p_purpose), '') = '' then
    raise exception 'Task is required';
  end if;
  if not exists (
    select 1 from public.tracker_users
    where auth_user_id = v_uid and role = 'employee' and is_active
  ) then raise exception 'Active employee profile required'; end if;
  if exists (select 1 from public.tracker_sessions where employee_id = v_uid and status = 'active') then
    raise exception 'You already have an active tracker session';
  end if;
  if exists (select 1 from public.tracker_requests where employee_id = v_uid and status = 'pending') then
    raise exception 'You already have a pending tracker request';
  end if;

  -- Expired reservations are never treated as active.
  perform public.tracker_expire_reservations();

  select requester_id, expires_at
  into v_res_requester, v_res_expires
  from public.tracker_reservations
  where tracker_id = p_tracker_id
  for update;

  if v_res_requester is not null and v_res_expires <= now() then
    delete from public.tracker_reservations where tracker_id = p_tracker_id;
    v_res_requester := null;
  end if;
  if v_res_requester is not null and v_res_requester <> v_uid then
    raise exception 'This tracker is reserved for another employee';
  end if;

  select * into v_tracker from public.asset_trackers where id = p_tracker_id for update;
  if not found or v_tracker.status <> 'available' then raise exception 'Tracker is not available'; end if;
  select name into v_name from public.tracker_users where auth_user_id = v_uid and is_active;
  insert into public.tracker_requests(employee_id, employee_name, tracker_id, tracker_name, purpose, from_date, to_date)
  values (v_uid, v_name, v_tracker.id, v_tracker.name, trim(p_purpose), p_from, p_to)
  returning id into v_request_id;
  update public.asset_trackers set status = 'requested' where id = v_tracker.id;

  if v_res_requester = v_uid then
    delete from public.tracker_reservations where tracker_id = p_tracker_id;
  end if;

  return v_request_id;
end;
$$;

revoke all on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz)
  from public, anon;
grant execute on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz)
  to authenticated;

revoke all on function public.tracker_request_holder(uuid) from public, anon;
grant execute on function public.tracker_request_holder(uuid) to authenticated;

revoke all on function public.tracker_decide_want_request(uuid, boolean)
  from public, anon;
grant execute on function public.tracker_decide_want_request(uuid, boolean)
  to authenticated;

do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'tracker_want_requests',
    'tracker_reservations'
  ] loop
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
      and not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = v_table
      ) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        v_table
      );
    end if;
  end loop;
end
$$;

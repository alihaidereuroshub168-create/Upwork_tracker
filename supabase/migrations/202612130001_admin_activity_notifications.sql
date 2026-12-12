-- Admin notifications for the current flow.
-- Employees start a free tracker directly and only the current holder of an
-- in-use tracker accepts or rejects a request. Admins never approve, but they
-- still need to see what happens, so these triggers send them an
-- informational notification (app bell + push) on each event.
--
-- The old "New tracker request" trigger was tied to the removed approval
-- path (tracker_requests), so it never fired again. It is dropped here.

drop trigger if exists tracker_request_admin_notification
  on public.tracker_requests;
drop function if exists public.tracker_notify_admins_of_request();

-- 1. Employee started a tracker -------------------------------------------
create or replace function public.tracker_notify_admins_session_start()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_code text;
begin
  select coalesce(u.name, 'An employee'), a.tracker_id
    into v_name, v_code
  from public.asset_trackers a
  left join public.tracker_users u on u.auth_user_id = new.employee_id
  where a.id = new.tracker_id;

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  )
  select admins.auth_user_id,
         'Tracker started',
         coalesce(v_name, 'An employee') || ' started ' ||
           coalesce(v_code, 'a tracker') ||
           coalesce(' for ' || new.project_name, '') || '.',
         'session_start',
         new.tracker_id
  from public.tracker_users admins
  where admins.role = 'admin' and admins.is_active;
  return new;
end;
$$;

drop trigger if exists tracker_admin_session_start on public.tracker_sessions;
create trigger tracker_admin_session_start
  after insert on public.tracker_sessions
  for each row execute function public.tracker_notify_admins_session_start();

-- 2. Employee released a tracker ------------------------------------------
create or replace function public.tracker_notify_admins_session_end()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_code text;
  v_minutes integer;
begin
  select coalesce(u.name, 'An employee'), a.tracker_id
    into v_name, v_code
  from public.asset_trackers a
  left join public.tracker_users u on u.auth_user_id = new.employee_id
  where a.id = new.tracker_id;

  v_minutes := greatest(
    1,
    floor(extract(epoch from (new.end_time - new.start_time)) / 60)::integer
  );

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  )
  select admins.auth_user_id,
         'Tracker released',
         coalesce(v_name, 'An employee') || ' stopped ' ||
           coalesce(v_code, 'a tracker') || ' after ' ||
           v_minutes || ' min.',
         'session_end',
         new.tracker_id
  from public.tracker_users admins
  where admins.role = 'admin' and admins.is_active;
  return new;
end;
$$;

drop trigger if exists tracker_admin_session_end on public.tracker_sessions;
create trigger tracker_admin_session_end
  after update of status on public.tracker_sessions
  for each row
  when (old.status = 'active' and new.status = 'finished'
        and new.end_time is not null)
  execute function public.tracker_notify_admins_session_end();

-- 3. Employee asked the holder for an in-use tracker ----------------------
create or replace function public.tracker_notify_admins_want_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_holder text;
begin
  select coalesce(u.name, 'another employee')
    into v_holder
  from public.tracker_users u
  where u.auth_user_id = new.holder_id;

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  )
  select admins.auth_user_id,
         'Tracker request',
         coalesce(new.requester_name, 'An employee') || ' asked ' ||
           coalesce(v_holder, 'the holder') || ' for ' ||
           coalesce(new.tracker_code, 'a tracker') || ' (' ||
           coalesce(new.priority, 'Medium') || ' priority).',
         'want_request_admin',
         new.tracker_id
  from public.tracker_users admins
  where admins.role = 'admin' and admins.is_active;
  return new;
end;
$$;

drop trigger if exists tracker_admin_want_request
  on public.tracker_want_requests;
create trigger tracker_admin_want_request
  after insert on public.tracker_want_requests
  for each row execute function public.tracker_notify_admins_want_request();

revoke all on function public.tracker_notify_admins_session_start()
  from public, anon, authenticated;
revoke all on function public.tracker_notify_admins_session_end()
  from public, anon, authenticated;
revoke all on function public.tracker_notify_admins_want_request()
  from public, anon, authenticated;

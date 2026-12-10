alter table public.tracker_sessions
  add column if not exists no_response_notified_at timestamptz;

create or replace function public.tracker_is_active_user()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.tracker_users
    where auth_user_id = (select auth.uid())
      and is_active
  );
$$;
revoke all on function public.tracker_is_active_user() from public, anon;
grant execute on function public.tracker_is_active_user() to authenticated;

create or replace function public.tracker_release_asset(
  p_session_id uuid,
  p_finished boolean default true
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session public.tracker_sessions%rowtype;
  v_tracker public.asset_trackers%rowtype;
  v_actor_name text;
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
  if v_session.employee_id <> v_uid and not public.tracker_is_admin() then
    raise exception 'Not allowed to release this tracker';
  end if;
  if v_session.employee_id = v_uid
    and not public.tracker_is_active_user() then
    raise exception 'Active employee account required';
  end if;
  if p_finished is null
    or (v_session.employee_id = v_uid and not p_finished)
    or (v_session.employee_id <> v_uid and p_finished) then
    raise exception 'The release action does not match the current user';
  end if;

  select * into v_tracker
  from public.asset_trackers
  where id = v_session.tracker_id
  for update;
  if not found then
    raise exception 'Tracker not found';
  end if;

  select name into v_actor_name
  from public.tracker_users
  where auth_user_id = v_uid;

  update public.tracker_sessions
  set status = case when p_finished then 'finished' else 'released' end,
      end_time = now()
  where id = v_session.id;

  update public.asset_trackers
  set status = 'available',
      assigned_to_employee_id = null,
      session_start_time = null,
      last_confirmation_time = null
  where id = v_tracker.id;

  if not p_finished then
    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_session.employee_id,
      'Tracker released',
      'An administrator released ' || v_tracker.tracker_id || '.',
      'release',
      v_tracker.id
    );
    insert into public.tracker_audit_logs(
      admin_id, admin_name, action, details, target_id
    ) values (
      v_uid,
      coalesce(v_actor_name, ''),
      'release_tracker',
      'Admin released ' || v_tracker.tracker_id,
      v_tracker.id
    );
  end if;
end;
$$;

create or replace function public.tracker_mark_pending_confirmation(
  p_session_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session public.tracker_sessions%rowtype;
begin
  if auth.uid() is null or not public.tracker_is_active_user() then
    raise exception 'Sign in is required';
  end if;

  select * into v_session
  from public.tracker_sessions
  where id = p_session_id
    and employee_id = auth.uid()
    and status = 'active'
  for update;
  if not found then
    raise exception 'Active session not found for current user';
  end if;

  update public.asset_trackers
  set status = 'pendingConfirmation'
  where id = v_session.tracker_id;
end;
$$;

create or replace function public.tracker_confirm_still_using(
  p_session_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session public.tracker_sessions%rowtype;
begin
  if auth.uid() is null or not public.tracker_is_active_user() then
    raise exception 'Sign in is required';
  end if;

  select * into v_session
  from public.tracker_sessions
  where id = p_session_id
    and employee_id = auth.uid()
    and status = 'active'
  for update;
  if not found then
    raise exception 'Active session not found for current user';
  end if;

  update public.tracker_sessions
  set last_confirmed_at = now(),
      confirmation_count = confirmation_count + 1,
      no_response_notified_at = null
  where id = v_session.id;

  update public.asset_trackers
  set last_confirmation_time = now(),
      status = 'inUse'
  where id = v_session.tracker_id;
end;
$$;

create or replace function public.tracker_notify_admins_no_response(
  p_session_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session public.tracker_sessions%rowtype;
  v_tracker public.asset_trackers%rowtype;
  v_employee_name text;
begin
  if auth.uid() is null or not public.tracker_is_active_user() then
    raise exception 'Sign in is required';
  end if;

  select * into v_session
  from public.tracker_sessions
  where id = p_session_id
    and employee_id = auth.uid()
    and status = 'active'
  for update;
  if not found then
    raise exception 'Active session not found for current user';
  end if;

  select * into v_tracker
  from public.asset_trackers
  where id = v_session.tracker_id;
  if not found or v_tracker.status <> 'pendingConfirmation' then
    return;
  end if;
  if v_session.no_response_notified_at is not null then
    return;
  end if;

  update public.tracker_sessions
  set no_response_notified_at = now()
  where id = v_session.id;

  select name into v_employee_name
  from public.tracker_users
  where auth_user_id = v_session.employee_id;

  insert into public.tracker_notifications(
    user_id, title, body, type, related_tracker_id
  )
  select auth_user_id,
         'No response from ' || coalesce(v_employee_name, 'employee'),
         coalesce(v_employee_name, 'The employee') ||
           ' did not answer the usage reminder for ' ||
           v_tracker.tracker_id || '. The session is still active.',
         'no_response',
         v_tracker.id
  from public.tracker_users
  where role = 'admin' and is_active;
end;
$$;

revoke all on function public.tracker_release_asset(uuid, boolean)
  from public, anon;
revoke all on function public.tracker_mark_pending_confirmation(uuid)
  from public, anon;
revoke all on function public.tracker_confirm_still_using(uuid)
  from public, anon;
revoke all on function public.tracker_notify_admins_no_response(uuid)
  from public, anon;
grant execute on function public.tracker_release_asset(uuid, boolean)
  to authenticated;
grant execute on function public.tracker_mark_pending_confirmation(uuid)
  to authenticated;
grant execute on function public.tracker_confirm_still_using(uuid)
  to authenticated;
grant execute on function public.tracker_notify_admins_no_response(uuid)
  to authenticated;


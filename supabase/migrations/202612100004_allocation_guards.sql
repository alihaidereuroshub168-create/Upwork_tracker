-- Harden request approval against state that changed after the request was
-- submitted. Replaces the version created in
-- 20261209024329_tracker_backend.sql (already applied to the hosted project).
--
-- Guards added:
--   * the requesting employee must still be an active employee;
--   * the tracker must still be in the 'requested' state (it cannot be
--     approved after being disabled or otherwise released);
--   * the existing one-active-session-per-employee/tracker checks stay.
create or replace function public.tracker_decide_request(
  p_request_id uuid, p_approve boolean
) returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.tracker_requests%rowtype;
  v_admin_name text;
  v_session_id uuid;
  v_tracker_status text;
begin
  if v_uid is null or not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;

  select name into v_admin_name
  from public.tracker_users
  where auth_user_id = v_uid;

  select * into v_req
  from public.tracker_requests
  where id = p_request_id
  for update;
  if not found or v_req.status <> 'pending' then
    raise exception 'Request is no longer pending';
  end if;

  select status into v_tracker_status
  from public.asset_trackers
  where id = v_req.tracker_id
  for update;
  if not found then
    raise exception 'Tracker not found';
  end if;

  if p_approve then
    if not exists (
      select 1
      from public.tracker_users
      where auth_user_id = v_req.employee_id
        and role = 'employee'
        and is_active
    ) then
      raise exception 'Employee account is inactive';
    end if;
    if v_tracker_status <> 'requested' then
      raise exception 'Tracker is no longer available for this request';
    end if;
    if exists (
      select 1 from public.tracker_sessions
      where employee_id = v_req.employee_id and status = 'active'
    ) or exists (
      select 1 from public.tracker_sessions
      where tracker_id = v_req.tracker_id and status = 'active'
    ) then
      raise exception 'Employee or tracker already has an active session';
    end if;

    insert into public.tracker_sessions(employee_id, tracker_id)
    values (v_req.employee_id, v_req.tracker_id)
    returning id into v_session_id;

    update public.asset_trackers
    set status = 'inUse',
        assigned_to_employee_id = v_req.employee_id,
        session_start_time = now(),
        last_confirmation_time = now()
    where id = v_req.tracker_id;

    update public.tracker_requests
    set status = 'approved', decided_at = now(), decided_by = v_uid
    where id = v_req.id;

    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_req.employee_id,
      'Tracker request approved',
      'Your request for ' || v_req.tracker_name || ' was approved.',
      'approval',
      v_req.tracker_id
    );

    insert into public.tracker_audit_logs(
      admin_id, admin_name, action, details, target_id
    ) values (
      v_uid,
      coalesce(v_admin_name, ''),
      'approve_request',
      v_req.tracker_name,
      v_req.id
    );

    return v_session_id;
  else
    update public.tracker_requests
    set status = 'rejected', decided_at = now(), decided_by = v_uid
    where id = v_req.id;

    update public.asset_trackers
    set status = 'available'
    where id = v_req.tracker_id and status = 'requested';

    insert into public.tracker_notifications(
      user_id, title, body, type, related_tracker_id
    ) values (
      v_req.employee_id,
      'Tracker request declined',
      'Your request for ' || v_req.tracker_name || ' was declined.',
      'rejection',
      v_req.tracker_id
    );

    insert into public.tracker_audit_logs(
      admin_id, admin_name, action, details, target_id
    ) values (
      v_uid,
      coalesce(v_admin_name, ''),
      'reject_request',
      v_req.tracker_name,
      v_req.id
    );

    return null;
  end if;
end;
$$;

revoke all on function public.tracker_decide_request(uuid, boolean)
  from public, anon;
grant execute on function public.tracker_decide_request(uuid, boolean)
  to authenticated;

-- Allow an employee to request an in-use tracker even while they are using
-- another tracker. The Request button shows only on in-use trackers.
-- The 5-minute cooldown stays per employee + tracker (unchanged).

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

revoke all on function public.tracker_request_holder(uuid, text)
  from public, anon;
grant execute on function public.tracker_request_holder(uuid, text)
  to authenticated;

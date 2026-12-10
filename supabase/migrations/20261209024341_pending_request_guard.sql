create unique index if not exists tracker_requests_one_pending_per_employee
  on public.tracker_requests(employee_id)
  where status = 'pending';

create or replace function public.tracker_request_asset(
  p_tracker_id uuid, p_purpose text, p_from timestamptz, p_to timestamptz
) returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tracker public.asset_trackers%rowtype;
  v_name text;
  v_request_id uuid;
begin
  if v_uid is null then raise exception 'Sign in is required'; end if;
  if p_to < p_from then raise exception 'End time must be after start time'; end if;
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
  select * into v_tracker from public.asset_trackers where id = p_tracker_id for update;
  if not found or v_tracker.status <> 'available' then raise exception 'Tracker is not available'; end if;
  select name into v_name from public.tracker_users where auth_user_id = v_uid and is_active;
  insert into public.tracker_requests(employee_id, employee_name, tracker_id, tracker_name, purpose, from_date, to_date)
  values (v_uid, v_name, v_tracker.id, v_tracker.name, coalesce(p_purpose, ''), p_from, p_to)
  returning id into v_request_id;
  update public.asset_trackers set status = 'requested' where id = v_tracker.id;
  return v_request_id;
end;
$$;

revoke all on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz) from public, anon;
grant execute on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz) to authenticated;
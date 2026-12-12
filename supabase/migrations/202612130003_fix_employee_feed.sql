-- Fix the employee feed: the reservation migration replaced
-- tracker_sync_employee_status and lost the project name and the real start
-- time. Without them the app hides in-use trackers ("No trackers in use.").
-- This version keeps both, plus the new reservation fields.

create or replace function public.tracker_sync_employee_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_task text;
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
    id, tracker_code, status, task_name, project_name, started_at,
    reserved_until, reserved_for_employee_id
  ) values (
    new.id,
    new.tracker_id,
    case when new.status = 'available' then 'available' else 'inUse' end,
    v_task,
    v_project,
    v_start,
    new.reserved_until,
    new.reserved_for_employee_id
  )
  on conflict (id) do update
  set tracker_code = excluded.tracker_code,
      status = excluded.status,
      task_name = excluded.task_name,
      project_name = excluded.project_name,
      started_at = excluded.started_at,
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

-- A start writes the session first and the tracker second, so the session is
-- there when the trigger runs. Fill in the rows that were already live.
update public.tracker_employee_status f
set project_name = s.project_name,
    started_at = s.start_time,
    status = 'inUse'
from public.tracker_sessions s
where s.tracker_id = f.id
  and s.status = 'active';

update public.tracker_employee_status f
set status = 'available',
    project_name = null,
    started_at = null,
    reserved_until = null,
    reserved_for_employee_id = null
where not exists (
  select 1 from public.tracker_sessions s
  where s.tracker_id = f.id and s.status = 'active'
);

revoke all on function public.tracker_sync_employee_status()
  from public, anon, authenticated;

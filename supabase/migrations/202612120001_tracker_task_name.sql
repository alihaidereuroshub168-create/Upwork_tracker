-- Adds the task name (the approved request's purpose) to the employee
-- tracker feed. Employees still see only tracker code, status and task name.
-- Idempotent: safe to re-run.
alter table public.tracker_employee_status
  add column if not exists task_name text;

alter table public.tracker_employee_status
  add column if not exists reserved_until timestamptz;

-- Feed rows keep the same shape, now including the task name of the
-- approved request that owns the active session. The reservation timestamp
-- is maintained separately by the want-request migration.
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
    id, tracker_code, status, task_name
  ) values (
    new.id,
    new.tracker_id,
    case when new.status = 'available' then 'available' else 'inUse' end,
    v_task
  )
  on conflict (id) do update
  set tracker_code = excluded.tracker_code,
      status = excluded.status,
      task_name = excluded.task_name;
  return new;
end;
$$;

drop trigger if exists tracker_sync_employee_status on public.asset_trackers;
create trigger tracker_sync_employee_status
  after insert or update of tracker_id, status, assigned_to_employee_id
  on public.asset_trackers
  for each row execute function public.tracker_sync_employee_status();

-- The approval writes the request status AFTER the tracker update, so the
-- asset trigger cannot see the approved request yet. This trigger fills the
-- task name as soon as the request becomes approved.
create or replace function public.tracker_request_task_name()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'approved' then
    update public.tracker_employee_status s
    set task_name = new.purpose
    where s.id = new.tracker_id
      and exists (
        select 1
        from public.asset_trackers a
        where a.id = new.tracker_id
          and a.status <> 'available'
          and a.assigned_to_employee_id = new.employee_id
      );
  end if;
  return new;
end;
$$;

drop trigger if exists tracker_requests_task_name on public.tracker_requests;
create trigger tracker_requests_task_name
  after insert or update of status, purpose on public.tracker_requests
  for each row execute function public.tracker_request_task_name();

-- Backfill the task name for trackers that are already in use.
insert into public.tracker_employee_status(id, tracker_code, status, task_name)
select
  t.id,
  t.tracker_id,
  case when t.status = 'available' then 'available' else 'inUse' end,
  case when t.status = 'available' then null else (
    select r.purpose
    from public.tracker_requests r
    where r.tracker_id = t.id
      and r.employee_id = t.assigned_to_employee_id
      and r.status = 'approved'
    order by r.decided_at desc nulls last, r.requested_at desc
    limit 1
  ) end
from public.asset_trackers t
on conflict (id) do update
set tracker_code = excluded.tracker_code,
    status = excluded.status,
    task_name = excluded.task_name;

revoke all on function public.tracker_request_task_name()
  from public, anon, authenticated;

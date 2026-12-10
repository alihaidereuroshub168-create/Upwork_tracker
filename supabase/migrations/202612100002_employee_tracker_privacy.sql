create table if not exists public.tracker_employee_status (
  id uuid primary key references public.asset_trackers(id) on delete cascade,
  tracker_code text not null unique,
  status text not null check (status in ('available', 'inUse'))
);

alter table public.tracker_employee_status enable row level security;
drop policy if exists tracker_employee_status_read on public.tracker_employee_status;
create policy tracker_employee_status_read on public.tracker_employee_status
  for select to authenticated using (true);

grant select on public.tracker_employee_status to authenticated;
revoke insert, update, delete on public.tracker_employee_status
  from anon, authenticated;

create or replace function public.tracker_sync_employee_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.tracker_employee_status(id, tracker_code, status)
  values (
    new.id,
    new.tracker_id,
    case when new.status = 'available' then 'available' else 'inUse' end
  )
  on conflict (id) do update
  set tracker_code = excluded.tracker_code,
      status = excluded.status;
  return new;
end;
$$;

drop trigger if exists tracker_sync_employee_status on public.asset_trackers;
create trigger tracker_sync_employee_status
  after insert or update of tracker_id, status on public.asset_trackers
  for each row execute function public.tracker_sync_employee_status();

insert into public.tracker_employee_status(id, tracker_code, status)
select id,
       tracker_id,
       case when status = 'available' then 'available' else 'inUse' end
from public.asset_trackers
on conflict (id) do update
set tracker_code = excluded.tracker_code,
    status = excluded.status;

drop policy if exists asset_trackers_read_authenticated on public.asset_trackers;
drop policy if exists asset_trackers_admin_read on public.asset_trackers;
create policy asset_trackers_admin_read on public.asset_trackers
  for select to authenticated using (public.tracker_is_admin());

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
    and not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'tracker_employee_status'
    ) then
    alter publication supabase_realtime
      add table public.tracker_employee_status;
  end if;
end
$$;

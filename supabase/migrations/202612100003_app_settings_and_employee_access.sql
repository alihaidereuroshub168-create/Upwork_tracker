create table if not exists public.tracker_app_settings (
  id boolean primary key default true check (id),
  reminder_interval_minutes integer not null default 60
    check (reminder_interval_minutes in (40, 60))
);

insert into public.tracker_app_settings(id, reminder_interval_minutes)
values (true, 60)
on conflict (id) do nothing;

alter table public.tracker_app_settings enable row level security;
drop policy if exists tracker_app_settings_read on public.tracker_app_settings;
create policy tracker_app_settings_read on public.tracker_app_settings
  for select to authenticated using (true);
-- Settings are read-only for clients; changes go through the audited
-- tracker_set_reminder_interval() RPC below. Do not add a direct UPDATE
-- policy here: the UPDATE grant is revoked at the end of this migration.
grant select on public.tracker_app_settings to authenticated;

drop policy if exists tracker_employee_status_read
  on public.tracker_employee_status;
create policy tracker_employee_status_read
  on public.tracker_employee_status
  for select to authenticated
  using (public.tracker_is_active_user());

drop policy if exists tracker_requests_read_owner_admin
  on public.tracker_requests;
create policy tracker_requests_read_owner_admin
  on public.tracker_requests
  for select to authenticated
  using (
    (employee_id = (select auth.uid())
      and public.tracker_is_active_user())
    or public.tracker_is_admin()
  );

drop policy if exists tracker_sessions_read_owner_admin
  on public.tracker_sessions;
create policy tracker_sessions_read_owner_admin
  on public.tracker_sessions
  for select to authenticated
  using (
    (employee_id = (select auth.uid())
      and public.tracker_is_active_user())
    or public.tracker_is_admin()
  );

drop policy if exists tracker_notifications_read_owner_admin
  on public.tracker_notifications;
create policy tracker_notifications_read_owner_admin
  on public.tracker_notifications
  for select to authenticated
  using (
    (user_id = (select auth.uid()) and public.tracker_is_active_user())
    or public.tracker_is_admin()
  );

create or replace function public.tracker_set_employee_active(
  p_employee_id uuid,
  p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := auth.uid();
  v_admin_name text;
  v_employee_name text;
  v_old_is_active boolean;
  v_session public.tracker_sessions%rowtype;
begin
  if v_admin_id is null or not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;
  if p_employee_id is null or p_is_active is null
    or p_employee_id = v_admin_id then
    raise exception 'Invalid employee status change';
  end if;

  select name, is_active
  into v_employee_name, v_old_is_active
  from public.tracker_users
  where auth_user_id = p_employee_id and role = 'employee'
  for update;
  if not found then
    raise exception 'Employee not found';
  end if;

  if v_old_is_active = p_is_active then
    return;
  end if;

  update public.tracker_users
  set is_active = p_is_active
  where auth_user_id = p_employee_id;

  -- A deactivated employee can no longer release their tracker (the
  -- release RPC requires an active account), so end any active session
  -- here and free the tracker instead of leaving it stuck In Use.
  if not p_is_active then
    for v_session in
      select *
      from public.tracker_sessions
      where employee_id = p_employee_id and status = 'active'
      for update
    loop
      update public.tracker_sessions
      set status = 'released', end_time = now()
      where id = v_session.id;

      update public.asset_trackers
      set status = 'available',
          assigned_to_employee_id = null,
          session_start_time = null,
          last_confirmation_time = null
      where id = v_session.tracker_id;
    end loop;
  end if;

  select name into v_admin_name
  from public.tracker_users
  where auth_user_id = v_admin_id;

  insert into public.tracker_audit_logs(
    admin_id, admin_name, action, details, target_id
  ) values (
    v_admin_id,
    coalesce(v_admin_name, ''),
    case when p_is_active then 'activate_employee'
         else 'deactivate_employee' end,
    case when p_is_active then 'Activated ' else 'Deactivated ' end
      || coalesce(v_employee_name, ''),
    p_employee_id
  );
end;
$$;

revoke all on function public.tracker_set_employee_active(uuid, boolean)
  from public, anon;
grant execute on function public.tracker_set_employee_active(uuid, boolean)
  to authenticated;

create or replace function public.tracker_set_reminder_interval(
  p_minutes integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := auth.uid();
  v_admin_name text;
begin
  if v_admin_id is null or not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;
  if p_minutes not in (40, 60) then
    raise exception 'Reminder interval must be 40 or 60 minutes';
  end if;

  update public.tracker_app_settings
  set reminder_interval_minutes = p_minutes
  where id = true;
  if not found then
    raise exception 'Application settings are not initialized';
  end if;

  select name into v_admin_name
  from public.tracker_users
  where auth_user_id = v_admin_id;

  insert into public.tracker_audit_logs(
    admin_id, admin_name, action, details
  ) values (
    v_admin_id,
    coalesce(v_admin_name, ''),
    'change_reminder_interval',
    'Set usage reminder interval to ' || p_minutes || ' minutes'
  );
end;
$$;

revoke all on function public.tracker_set_reminder_interval(integer)
  from public, anon;
grant execute on function public.tracker_set_reminder_interval(integer)
  to authenticated;

create or replace function public.tracker_add_asset(
  p_tracker_id text,
  p_name text,
  p_device_ref text,
  p_model text,
  p_serial text,
  p_category text,
  p_status text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := auth.uid();
  v_admin_name text;
  v_tracker_id uuid;
begin
  if v_admin_id is null or not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;
  if coalesce(trim(p_tracker_id), '') = ''
    or coalesce(trim(p_name), '') = ''
    or coalesce(trim(p_status), '') not in ('available', 'disabled') then
    raise exception 'Tracker ID, name, and a valid initial status are required';
  end if;

  insert into public.asset_trackers(
    tracker_id, name, device_ref, model, serial, category, status
  ) values (
    trim(p_tracker_id),
    trim(p_name),
    coalesce(p_device_ref, ''),
    coalesce(p_model, ''),
    coalesce(p_serial, ''),
    coalesce(p_category, ''),
    p_status
  )
  returning id into v_tracker_id;

  select name into v_admin_name
  from public.tracker_users
  where auth_user_id = v_admin_id;

  insert into public.tracker_audit_logs(
    admin_id, admin_name, action, details, target_id
  ) values (
    v_admin_id,
    coalesce(v_admin_name, ''),
    'create_tracker',
    'Added tracker ' || trim(p_tracker_id),
    v_tracker_id
  );
  return v_tracker_id;
end;
$$;

revoke all on function public.tracker_add_asset(
  text, text, text, text, text, text, text
) from public, anon;
grant execute on function public.tracker_add_asset(
  text, text, text, text, text, text, text
) to authenticated;

create or replace function public.tracker_set_tracker_disabled(
  p_tracker_id uuid,
  p_disabled boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := auth.uid();
  v_admin_name text;
  v_tracker_code text;
  v_tracker_status text;
begin
  if v_admin_id is null or not public.tracker_is_admin() then
    raise exception 'Admin access required';
  end if;
  if p_tracker_id is null or p_disabled is null then
    raise exception 'Invalid tracker status change';
  end if;

  select tracker_id, status
  into v_tracker_code, v_tracker_status
  from public.asset_trackers
  where id = p_tracker_id
  for update;
  if not found then
    raise exception 'Tracker not found';
  end if;
  if v_tracker_status not in ('available', 'disabled') then
    raise exception 'Release or resolve the tracker before disabling it';
  end if;

  update public.asset_trackers
  set status = case when p_disabled then 'disabled' else 'available' end
  where id = p_tracker_id;

  select name into v_admin_name
  from public.tracker_users
  where auth_user_id = v_admin_id;

  insert into public.tracker_audit_logs(
    admin_id, admin_name, action, details, target_id
  ) values (
    v_admin_id,
    coalesce(v_admin_name, ''),
    case when p_disabled then 'disable_tracker' else 'enable_tracker' end,
    case when p_disabled then 'Disabled ' else 'Enabled ' end
      || coalesce(v_tracker_code, ''),
    p_tracker_id
  );
end;
$$;

revoke all on function public.tracker_set_tracker_disabled(uuid, boolean)
  from public, anon;
grant execute on function public.tracker_set_tracker_disabled(uuid, boolean)
  to authenticated;

revoke all on function public.tracker_sync_employee_status()
  from public, anon, authenticated;

revoke insert, update, delete on public.tracker_app_settings
  from authenticated;
revoke insert, update, delete on public.asset_trackers
  from authenticated;
revoke insert, update, delete on public.tracker_users
  from authenticated;

do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'tracker_users',
    'asset_trackers',
    'tracker_requests',
    'tracker_sessions',
    'tracker_notifications',
    'tracker_audit_logs',
    'tracker_employee_status'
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

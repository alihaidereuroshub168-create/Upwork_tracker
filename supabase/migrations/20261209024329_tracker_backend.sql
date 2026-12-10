-- Tracker Management app schema. Additive migration; existing field-service tables stay unchanged.
create table if not exists public.tracker_users (
  auth_user_id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  email text not null,
  role text not null default 'employee' check (role in ('admin', 'employee')),
  department text not null default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.asset_trackers (
  id uuid primary key default gen_random_uuid(),
  tracker_id text not null unique,
  name text not null,
  device_ref text not null default '',
  model text not null default '',
  serial text not null default '',
  category text not null default '',
  status text not null default 'available'
    check (status in ('available', 'requested', 'inUse', 'pendingConfirmation', 'disabled')),
  assigned_to_employee_id uuid references public.tracker_users(auth_user_id),
  session_start_time timestamptz,
  last_confirmation_time timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.tracker_requests (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.tracker_users(auth_user_id),
  employee_name text not null,
  tracker_id uuid not null references public.asset_trackers(id),
  tracker_name text not null,
  purpose text not null default '',
  from_date timestamptz not null,
  to_date timestamptz not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  requested_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid references public.tracker_users(auth_user_id),
  constraint tracker_request_dates_valid check (to_date >= from_date)
);

create table if not exists public.tracker_sessions (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.tracker_users(auth_user_id),
  tracker_id uuid not null references public.asset_trackers(id),
  start_time timestamptz not null default now(),
  end_time timestamptz,
  last_confirmed_at timestamptz not null default now(),
  status text not null default 'active' check (status in ('active', 'finished', 'released')),
  confirmation_count integer not null default 0 check (confirmation_count >= 0)
);
create unique index if not exists tracker_sessions_one_active_per_tracker
  on public.tracker_sessions(tracker_id) where status = 'active';
create unique index if not exists tracker_sessions_one_active_per_employee
  on public.tracker_sessions(employee_id) where status = 'active';

create table if not exists public.tracker_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.tracker_users(auth_user_id) on delete cascade,
  title text not null,
  body text not null default '',
  type text not null default 'general',
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  related_tracker_id uuid references public.asset_trackers(id)
);

create table if not exists public.tracker_audit_logs (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references public.tracker_users(auth_user_id),
  admin_name text not null,
  action text not null,
  details text not null default '',
  target_id uuid,
  created_at timestamptz not null default now()
);

create table if not exists public.tracker_fcm_tokens (
  user_id uuid not null references public.tracker_users(auth_user_id) on delete cascade,
  token text not null,
  platform text not null default 'android' check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

create or replace function public.tracker_is_admin()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tracker_users
    where auth_user_id = (select auth.uid()) and role = 'admin' and is_active
  );
$$;

alter table public.tracker_users enable row level security;
alter table public.asset_trackers enable row level security;
alter table public.tracker_requests enable row level security;
alter table public.tracker_sessions enable row level security;
alter table public.tracker_notifications enable row level security;
alter table public.tracker_audit_logs enable row level security;
alter table public.tracker_fcm_tokens enable row level security;

drop policy if exists tracker_users_read_self_or_admin on public.tracker_users;
create policy tracker_users_read_self_or_admin on public.tracker_users
  for select to authenticated using (auth_user_id = (select auth.uid()) or public.tracker_is_admin());
drop policy if exists tracker_users_admin_write on public.tracker_users;
create policy tracker_users_admin_write on public.tracker_users
  for all to authenticated using (public.tracker_is_admin()) with check (public.tracker_is_admin());

drop policy if exists asset_trackers_read_authenticated on public.asset_trackers;
create policy asset_trackers_read_authenticated on public.asset_trackers
  for select to authenticated using (true);
drop policy if exists asset_trackers_admin_write on public.asset_trackers;
create policy asset_trackers_admin_write on public.asset_trackers
  for all to authenticated using (public.tracker_is_admin()) with check (public.tracker_is_admin());

drop policy if exists tracker_requests_read_owner_admin on public.tracker_requests;
create policy tracker_requests_read_owner_admin on public.tracker_requests
  for select to authenticated using (employee_id = (select auth.uid()) or public.tracker_is_admin());
drop policy if exists tracker_sessions_read_owner_admin on public.tracker_sessions;
create policy tracker_sessions_read_owner_admin on public.tracker_sessions
  for select to authenticated using (employee_id = (select auth.uid()) or public.tracker_is_admin());

drop policy if exists tracker_notifications_read_owner_admin on public.tracker_notifications;
create policy tracker_notifications_read_owner_admin on public.tracker_notifications
  for select to authenticated using (user_id = (select auth.uid()) or public.tracker_is_admin());
drop policy if exists tracker_notifications_update_read_state on public.tracker_notifications;
create policy tracker_notifications_update_read_state on public.tracker_notifications
  for update to authenticated using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists tracker_audit_admin_read on public.tracker_audit_logs;
create policy tracker_audit_admin_read on public.tracker_audit_logs
  for select to authenticated using (public.tracker_is_admin());

drop policy if exists tracker_fcm_tokens_owner on public.tracker_fcm_tokens;
create policy tracker_fcm_tokens_owner on public.tracker_fcm_tokens
  for all to authenticated using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

grant select on public.tracker_users, public.asset_trackers, public.tracker_requests,
  public.tracker_sessions, public.tracker_notifications, public.tracker_audit_logs to authenticated;
grant insert, update, delete on public.tracker_users, public.asset_trackers to authenticated;
grant update (is_read) on public.tracker_notifications to authenticated;
grant select, insert, update, delete on public.tracker_fcm_tokens to authenticated;
grant execute on function public.tracker_is_admin() to authenticated;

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
  if exists (select 1 from public.tracker_sessions where employee_id = v_uid and status = 'active') then
    raise exception 'You already have an active tracker session';
  end if;
  select * into v_tracker from public.asset_trackers where id = p_tracker_id for update;
  if not found or v_tracker.status <> 'available' then raise exception 'Tracker is not available'; end if;
  select name into v_name from public.tracker_users where auth_user_id = v_uid and is_active;
  if v_name is null then raise exception 'Active user profile not found'; end if;
  insert into public.tracker_requests(employee_id, employee_name, tracker_id, tracker_name, purpose, from_date, to_date)
  values (v_uid, v_name, v_tracker.id, v_tracker.name, coalesce(p_purpose, ''), p_from, p_to)
  returning id into v_request_id;
  update public.asset_trackers set status = 'requested' where id = v_tracker.id;
  return v_request_id;
end;
$$;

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
begin
  if v_uid is null or not public.tracker_is_admin() then raise exception 'Admin access required'; end if;
  select name into v_admin_name from public.tracker_users where auth_user_id = v_uid;
  select * into v_req from public.tracker_requests where id = p_request_id for update;
  if not found or v_req.status <> 'pending' then raise exception 'Request is no longer pending'; end if;
  perform 1 from public.asset_trackers where id = v_req.tracker_id for update;
  if p_approve then
    if exists (select 1 from public.tracker_sessions where employee_id = v_req.employee_id and status = 'active')
       or exists (select 1 from public.tracker_sessions where tracker_id = v_req.tracker_id and status = 'active') then
      raise exception 'Employee or tracker already has an active session';
    end if;
    insert into public.tracker_sessions(employee_id, tracker_id) values (v_req.employee_id, v_req.tracker_id)
    returning id into v_session_id;
    update public.asset_trackers set status = 'inUse', assigned_to_employee_id = v_req.employee_id,
      session_start_time = now(), last_confirmation_time = now() where id = v_req.tracker_id;
    update public.tracker_requests set status = 'approved', decided_at = now(), decided_by = v_uid where id = v_req.id;
    insert into public.tracker_notifications(user_id, title, body, type, related_tracker_id)
    values (v_req.employee_id, 'Tracker request approved', 'Your request for ' || v_req.tracker_name || ' was approved.', 'approval', v_req.tracker_id);
    insert into public.tracker_audit_logs(admin_id, admin_name, action, details, target_id)
    values (v_uid, coalesce(v_admin_name, ''), 'approve_request', v_req.tracker_name, v_req.id);
    return v_session_id;
  else
    update public.tracker_requests set status = 'rejected', decided_at = now(), decided_by = v_uid where id = v_req.id;
    update public.asset_trackers set status = 'available' where id = v_req.tracker_id and status = 'requested';
    insert into public.tracker_notifications(user_id, title, body, type, related_tracker_id)
    values (v_req.employee_id, 'Tracker request declined', 'Your request for ' || v_req.tracker_name || ' was declined.', 'rejection', v_req.tracker_id);
    insert into public.tracker_audit_logs(admin_id, admin_name, action, details, target_id)
    values (v_uid, coalesce(v_admin_name, ''), 'reject_request', v_req.tracker_name, v_req.id);
    return null;
  end if;
end;
$$;

create or replace function public.tracker_confirm_still_using(p_session_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare v_session public.tracker_sessions%rowtype;
begin
  select * into v_session from public.tracker_sessions where id = p_session_id for update;
  if not found or v_session.employee_id <> auth.uid() or v_session.status <> 'active' then
    raise exception 'Active session not found for current user';
  end if;
  update public.tracker_sessions set last_confirmed_at = now(), confirmation_count = confirmation_count + 1
    where id = v_session.id;
  update public.asset_trackers set last_confirmation_time = now(), status = 'inUse' where id = v_session.tracker_id;
end;
$$;

create or replace function public.tracker_release_asset(p_session_id uuid, p_finished boolean default true)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare v_session public.tracker_sessions%rowtype;
begin
  select * into v_session from public.tracker_sessions where id = p_session_id for update;
  if not found or v_session.status <> 'active' then raise exception 'Active session not found'; end if;
  if v_session.employee_id <> auth.uid() and not public.tracker_is_admin() then raise exception 'Not allowed to release this tracker'; end if;
  update public.tracker_sessions set status = case when p_finished then 'finished' else 'released' end,
    end_time = now() where id = v_session.id;
  update public.asset_trackers set status = 'available', assigned_to_employee_id = null,
    session_start_time = null, last_confirmation_time = null where id = v_session.tracker_id;
end;
$$;

grant execute on function public.tracker_request_asset(uuid, text, timestamptz, timestamptz) to authenticated;
grant execute on function public.tracker_decide_request(uuid, boolean) to authenticated;
grant execute on function public.tracker_confirm_still_using(uuid) to authenticated;
grant execute on function public.tracker_release_asset(uuid, boolean) to authenticated;
create or replace function public.tracker_notify_admins_of_request()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.tracker_notifications(user_id, title, body, type, related_tracker_id)
  select auth_user_id,
         'New tracker request',
         new.employee_name || ' requested ' || new.tracker_name,
         'request',
         new.tracker_id
  from public.tracker_users
  where role = 'admin' and is_active;
  return new;
end;
$$;

drop trigger if exists tracker_request_admin_notification on public.tracker_requests;
create trigger tracker_request_admin_notification
  after insert on public.tracker_requests
  for each row execute function public.tracker_notify_admins_of_request();

revoke all on function public.tracker_notify_admins_of_request() from public, anon, authenticated;
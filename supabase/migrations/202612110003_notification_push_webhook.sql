-- Instant push delivery for in-app notifications.
--
-- Every INSERT into tracker_notifications is forwarded to the send-push
-- Edge Function, which looks up the recipient's FCM installation IDs and
-- delivers the push. The endpoint and shared secret live in Supabase Vault
-- (push_function_url, push_webhook_secret) so no secret is committed, and
-- the trigger is a no-op wherever those secrets are not configured.
--
-- reminder/no_response rows are skipped: send-due-reminders already sends
-- those itself with the session data the reminder actions need.
create extension if not exists pg_net with schema extensions;

create or replace function public.tracker_notifications_push()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, net, vault
as $$
declare
  push_url text;
  push_secret text;
begin
  if new.type in ('reminder', 'no_response') then
    return new;
  end if;

  select decrypted_secret into push_url
  from vault.decrypted_secrets
  where name = 'push_function_url'
  limit 1;

  select decrypted_secret into push_secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret'
  limit 1;

  if push_url is null or push_secret is null then
    return new;
  end if;

  perform net.http_post(
    url := push_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret', push_secret
    ),
    body := jsonb_build_object(
      'type', 'INSERT',
      'table', 'tracker_notifications',
      'schema', 'public',
      'record', to_jsonb(new)
    ),
    timeout_milliseconds := 5000
  );

  return new;
end;
$$;

revoke all on function public.tracker_notifications_push() from public;

drop trigger if exists tracker_notifications_send_push
  on public.tracker_notifications;
create trigger tracker_notifications_send_push
after insert on public.tracker_notifications
for each row execute function public.tracker_notifications_push();

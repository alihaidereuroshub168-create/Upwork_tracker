-- Runs send-due-reminders once a minute, replacing the client timer when
-- the app is closed.
--
-- The endpoint and the x-cron-secret value live in Supabase Vault
-- (reminder_cron_url, reminder_cron_secret) so nothing sensitive is in the
-- repo. run_due_reminders() returns null and sends nothing until both are
-- configured, which keeps local/dev databases inert.
create extension if not exists pg_cron with schema pg_catalog;

grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;

create or replace function public.run_due_reminders()
returns bigint
language plpgsql
security definer
set search_path = public, extensions, net, vault
as $$
declare
  reminder_url text;
  cron_secret text;
begin
  select decrypted_secret into reminder_url
  from vault.decrypted_secrets
  where name = 'reminder_cron_url'
  limit 1;

  select decrypted_secret into cron_secret
  from vault.decrypted_secrets
  where name = 'reminder_cron_secret'
  limit 1;

  if reminder_url is null or cron_secret is null then
    return null;
  end if;

  return net.http_post(
    url := reminder_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', cron_secret
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
end;
$$;

revoke all on function public.run_due_reminders() from public;

select cron.schedule(
  'send-due-reminders',
  '* * * * *',
  $$select public.run_due_reminders()$$
);

-- Restore the Vault secrets used by the notification push trigger.
--
-- `202612110003_notification_push_webhook.sql` reads push_function_url and
-- push_webhook_secret from Vault. A database reset deletes Vault, so the
-- trigger silently did nothing afterwards and no push reached the phones.
-- This migration recreates both rows.
--
-- push_webhook_secret must equal the PUSH_WEBHOOK_SECRET Edge Function
-- secret. If you rotate that secret, update this migration and re-run it.

do $$
declare
  v_url text := 'https://pzluouqbuyobpfslheom.supabase.co/functions/v1/send-push';
  v_secret text := '26c8f7ecc7d7db2aab26e1358bfa41b21a86c58c46d14778';
begin
  delete from vault.secrets
  where name in ('push_function_url', 'push_webhook_secret');

  perform vault.create_secret(
    v_url,
    'push_function_url',
    'send-push endpoint called by the tracker_notifications trigger'
  );
  perform vault.create_secret(
    v_secret,
    'push_webhook_secret',
    'x-push-secret header for send-push'
  );
end
$$;

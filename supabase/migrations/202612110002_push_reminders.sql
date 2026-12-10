-- Server-side usage reminders (send-due-reminders Edge Function).
--
-- The scheduler records when it last sent a reminder so the same
-- 40/60-minute interval is never pushed twice. The client timer keeps
-- using last_confirmed_at; this column is server bookkeeping only.
alter table public.tracker_sessions
  add column if not exists last_reminder_at timestamptz;

create index if not exists tracker_sessions_active_reminder_idx
  on public.tracker_sessions(last_confirmed_at, last_reminder_at)
  where status = 'active';

comment on column public.tracker_sessions.last_reminder_at is
  'When send-due-reminders last pushed a usage reminder for this session.';

// send-due-reminders — server-side scheduler for usage reminders.
//
// Run it every minute from Supabase Cron (see README). It replaces the
// client timer once the app is closed:
//
//   1. Finds ACTIVE sessions whose last confirmation is older than the
//      configured 40/60-minute interval.
//   2. Marks the tracker Pending Confirmation, writes an in-app
//      notification, and sends an FCM push carrying sessionId/trackerId
//      so the app can offer "Still Using / Finished".
//   3. Records the reminder in tracker_sessions.last_reminder_at so the
//      same interval is never sent twice.
//   4. After 15 unanswered minutes, writes a notification for every admin
//      (and pushes it). The session is NEVER ended automatically.
//
// Auth: `x-cron-secret: <REMINDER_CRON_SECRET>` for the scheduler, the
// service role key, or an admin's Supabase session (manual run/testing).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

import {
  getServiceKey,
  pruneUnregisteredTokens,
  sendPushToUsers,
} from "../_shared/fcm.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const NO_RESPONSE_MINUTES = 15;

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

type SessionRow = {
  id: string;
  employee_id: string;
  tracker_id: string;
  last_confirmed_at: string;
  last_reminder_at: string | null;
  no_response_notified_at: string | null;
};

async function isAuthorized(
  request: Request,
  admin: SupabaseClient,
  serviceKey: string,
): Promise<boolean> {
  const cronSecret = Deno.env.get("REMINDER_CRON_SECRET");
  if (cronSecret && request.headers.get("x-cron-secret") === cronSecret) {
    return true;
  }

  const token = request.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return false;
  if (token === serviceKey) return true;

  const { data, error } = await admin.auth.getUser(token);
  if (error || !data.user) return false;
  const { data: profile } = await admin
    .from("tracker_users")
    .select("role, is_active")
    .eq("auth_user_id", data.user.id)
    .maybeSingle();
  return profile?.role === "admin" && profile.is_active === true;
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return respond(405, { error: "Method not allowed" });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = getServiceKey();
  if (!url || !serviceKey) {
    return respond(500, { error: "Server configuration is missing" });
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  if (!(await isAuthorized(request, admin, serviceKey))) {
    return respond(401, { error: "Not allowed to run reminder checks" });
  }

  const { data: settings, error: settingsError } = await admin
    .from("tracker_app_settings")
    .select("reminder_interval_minutes")
    .eq("id", true)
    .maybeSingle();
  if (settingsError) {
    console.error("Could not read reminder settings:", settingsError);
    return respond(500, { error: "Could not read reminder settings" });
  }
  const intervalMinutes = Number(settings?.reminder_interval_minutes ?? 60);
  const intervalMs = intervalMinutes * 60_000;

  const { data: sessionRows, error: sessionError } = await admin
    .from("tracker_sessions")
    .select(
      "id, employee_id, tracker_id, last_confirmed_at, last_reminder_at, " +
        "no_response_notified_at",
    )
    .eq("status", "active");
  if (sessionError) {
    console.error("Could not read active sessions:", sessionError);
    return respond(500, { error: "Could not read active sessions" });
  }
  const sessions = (sessionRows ?? []) as SessionRow[];
  const now = Date.now();

  let remindersSent = 0;
  let noResponseSent = 0;
  const trackerCodes = new Map<string, string>();

  async function trackerCode(trackerId: string): Promise<string> {
    const cached = trackerCodes.get(trackerId);
    if (cached !== undefined) return cached;
    const { data } = await admin
      .from("asset_trackers")
      .select("tracker_id")
      .eq("id", trackerId)
      .maybeSingle();
    const code = String(data?.tracker_id ?? "tracker");
    trackerCodes.set(trackerId, code);
    return code;
  }

  for (const session of sessions) {
    const lastConfirmed = Date.parse(session.last_confirmed_at);
    if (Number.isNaN(lastConfirmed)) continue;
    const lastReminder = session.last_reminder_at
      ? Date.parse(session.last_reminder_at)
      : Number.NaN;
    // First interval runs from the last confirmation; after that, another
    // reminder is due every interval until the employee answers.
    let dueAt = lastConfirmed + intervalMs;
    if (!Number.isNaN(lastReminder)) {
      dueAt = Math.max(dueAt, lastReminder + intervalMs);
    }
    if (now < dueAt) continue;

    // Claim this reminder atomically so two overlapping runs cannot both
    // send it. The first branch handles the first reminder; the second
    // handles a later interval after an earlier reminder.
    const claimedAt = new Date().toISOString();
    let claim = await admin
      .from("tracker_sessions")
      .update({ last_reminder_at: claimedAt })
      .eq("id", session.id)
      .eq("status", "active")
      .is("last_reminder_at", null)
      .select("id");
    if (!claim.error && (claim.data ?? []).length === 0) {
      claim = await admin
        .from("tracker_sessions")
        .update({ last_reminder_at: claimedAt })
        .eq("id", session.id)
        .eq("status", "active")
        .lte("last_reminder_at", new Date(dueAt).toISOString())
        .select("id");
    }
    if (claim.error) {
      console.error("Could not claim reminder for", session.id, claim.error);
      continue;
    }
    if ((claim.data ?? []).length === 0) continue;

    const code = await trackerCode(session.tracker_id);
    const title = `Still using ${code}?`;
    const body =
      "Tap Still Using to keep your session, or Finished to release it.";

    const { error: trackerError } = await admin
      .from("asset_trackers")
      .update({ status: "pendingConfirmation" })
      .eq("id", session.tracker_id)
      .in("status", ["inUse", "pendingConfirmation"]);
    if (trackerError) {
      console.error("Could not mark tracker pending:", trackerError);
    }

    const { error: notifyError } = await admin
      .from("tracker_notifications")
      .insert({
        user_id: session.employee_id,
        title,
        body,
        type: "reminder",
        related_tracker_id: session.tracker_id,
      });
    if (notifyError) {
      console.error("Could not write reminder notification:", notifyError);
    }

    try {
      const results = await sendPushToUsers(admin, [session.employee_id], {
        title,
        body,
        data: {
          type: "reminder",
          sessionId: session.id,
          trackerId: session.tracker_id,
          trackerCode: code,
        },
      });
      await pruneUnregisteredTokens(admin, results);
      remindersSent += 1;
    } catch (error) {
      console.error("Could not push reminder for", session.id, error);
    }
  }

  // Unanswered reminders: notify every admin, keep the session ACTIVE.
  for (const session of sessions) {
    if (!session.last_reminder_at) continue;
    const lastReminder = Date.parse(session.last_reminder_at);
    if (Number.isNaN(lastReminder)) continue;
    if (session.no_response_notified_at) continue;
    const lastConfirmed = Date.parse(session.last_confirmed_at);
    // A confirmation after the reminder means the employee answered.
    if (!Number.isNaN(lastConfirmed) && lastConfirmed >= lastReminder) continue;
    if (now - lastReminder < NO_RESPONSE_MINUTES * 60_000) continue;

    const claim = await admin
      .from("tracker_sessions")
      .update({ no_response_notified_at: new Date().toISOString() })
      .eq("id", session.id)
      .eq("status", "active")
      .is("no_response_notified_at", null)
      .select("id");
    if (claim.error) {
      console.error("Could not claim no-response for", session.id, claim.error);
      continue;
    }
    if ((claim.data ?? []).length === 0) continue;

    const code = await trackerCode(session.tracker_id);
    const { data: employee } = await admin
      .from("tracker_users")
      .select("name")
      .eq("auth_user_id", session.employee_id)
      .maybeSingle();
    const employeeName = String(employee?.name ?? "The employee");
    const title = `No response from ${employeeName}`;
    const body =
      `${employeeName} did not answer the usage reminder for ${code}. ` +
      "The session is still active.";

    const { data: admins, error: adminError } = await admin
      .from("tracker_users")
      .select("auth_user_id")
      .eq("role", "admin")
      .eq("is_active", true);
    if (adminError) {
      console.error("Could not read admins:", adminError);
      continue;
    }
    const adminIds = ((admins ?? []) as { auth_user_id: string }[])
      .map((row) => row.auth_user_id);

    if (adminIds.length > 0) {
      const { error: insertError } = await admin
        .from("tracker_notifications")
        .insert(
          adminIds.map((adminId) => ({
            user_id: adminId,
            title,
            body,
            type: "no_response",
            related_tracker_id: session.tracker_id,
          })),
        );
      if (insertError) {
        console.error("Could not write admin notifications:", insertError);
      }
      try {
        const results = await sendPushToUsers(admin, adminIds, {
          title,
          body,
          data: { type: "no_response", trackerId: session.tracker_id },
        });
        await pruneUnregisteredTokens(admin, results);
      } catch (error) {
        console.error("Could not push no-response alert:", error);
      }
    }
    noResponseSent += 1;
  }

  return respond(200, {
    intervalMinutes,
    checkedSessions: sessions.length,
    remindersSent,
    noResponseSent,
  });
});

// send-push — delivers an FCM push notification to one or more users.
//
// Callers (all checked inside the function; verify_jwt is disabled for
// this endpoint in supabase/config.jsonc so cron/webhooks without a
// Supabase JWT can reach it):
//   - an admin's Supabase session (manual test / future use),
//   - the service role key (internal callers),
//   - `x-push-secret: <PUSH_WEBHOOK_SECRET>` for a Database Webhook on
//     tracker_notifications INSERT.
//
// Direct body:
//   { "userIds": ["..."], "title": "...", "body": "...", "type": "release",
//     "data": { ... } }
// Webhook body (Supabase Database Webhook payload):
//   { "type": "INSERT", "record": { "user_id": "...", "title": "...", ... } }
//
// Reminder pushes are skipped here: send-due-reminders sends those with
// the sessionId the app needs for its "Still Using / Finished" buttons.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

import {
  getFidsForUsers,
  getServiceKey,
  pruneUnregisteredTokens,
  sendPushToFid,
  sendPushToUsers,
  validateFcmCredentials,
} from "../_shared/fcm.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-push-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

type PushBody = {
  record?: Record<string, unknown>;
  userId?: string;
  userIds?: string[];
  title?: string;
  body?: string;
  type?: string;
  relatedTrackerId?: string;
  data?: Record<string, unknown>;
  /** Validate the service-account secrets without sending anything. */
  dryRun?: boolean;
  /** Send a real test notification to exactly one user. */
  test?: boolean;
};

async function isAuthorized(
  request: Request,
  admin: SupabaseClient,
  serviceKey: string,
): Promise<boolean> {
  const pushSecret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  if (pushSecret && request.headers.get("x-push-secret") === pushSecret) {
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
    return respond(401, { error: "Not allowed to send push notifications" });
  }

  let body: PushBody;
  try {
    body = await request.json() as PushBody;
  } catch {
    return respond(400, { error: "Invalid JSON body" });
  }

  // Dry run / test path: validate the FCM service-account secrets, then
  // optionally send one real (or FCM-validated) message to one user.
  if (body.dryRun === true || body.test === true) {
    try {
      await validateFcmCredentials();
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      console.error("FCM credential validation failed:", error);
      return respond(500, {
        credentialsValid: false,
        error: `FCM credentials are invalid: ${message}`,
      });
    }

    if (body.test !== true) {
      return respond(200, { dryRun: true, credentialsValid: true });
    }

    const singleUser = body.userId ??
      (Array.isArray(body.userIds) && body.userIds.length === 1
        ? body.userIds[0]
        : undefined);
    if (!singleUser) {
      return respond(400, {
        error: "test requires exactly one userId (the employee's " +
          "tracker_users.auth_user_id)",
      });
    }

    let fids: string[];
    try {
      fids = await getFidsForUsers(admin, [String(singleUser)]);
    } catch (error) {
      console.error("Could not read the user's installation IDs:", error);
      return respond(500, { error: "Could not read push targets" });
    }
    if (fids.length === 0) {
      return respond(404, {
        credentialsValid: true,
        error: "That user has no registered device. They must sign in on " +
          "the app once so tracker_fcm_tokens gets a row.",
      });
    }

    const title = String(body.title ?? "").trim() || "Test notification";
    const text = String(body.body ?? "").trim() ||
      "Push notifications are working.";
    const extraData: Record<string, string> = {};
    for (const [key, value] of Object.entries(body.data ?? {})) {
      if (value !== null && value !== undefined) extraData[key] = String(value);
    }

    try {
      const results = await Promise.all(
        fids.map((fid) =>
          sendPushToFid(fid, {
            title,
            body: text,
            data: { type: "test", ...extraData },
          }, { validateOnly: body.dryRun === true })
        ),
      );
      if (body.dryRun !== true) {
        await pruneUnregisteredTokens(admin, results);
      }
      return respond(200, {
        test: true,
        dryRun: body.dryRun === true,
        credentialsValid: true,
        targets: fids.length,
        sent: results.filter((result) => result.ok).length,
        failed: results.filter((result) => !result.ok).length,
        results,
      });
    } catch (error) {
      console.error("Test push failed:", error);
      return respond(500, { error: "Could not send the test push" });
    }
  }

  // Database Webhook payload.
  if (body.record) {
    const record = body.record;
    const type = String(record.type ?? "general");
    if (type === "reminder") {
      return respond(200, { sent: 0, skipped: "reminder handled by scheduler" });
    }
    const userId = String(record.user_id ?? "");
    const title = String(record.title ?? "");
    const text = String(record.body ?? "");
    if (!userId || !title) {
      return respond(400, { error: "Notification record is incomplete" });
    }
    const relatedTrackerId = record.related_tracker_id == null
      ? undefined
      : String(record.related_tracker_id);
    try {
      const results = await sendPushToUsers(admin, [userId], {
        title,
        body: text,
        data: { type, trackerId: relatedTrackerId },
      });
      await pruneUnregisteredTokens(admin, results);
      return respond(200, {
        sent: results.filter((result) => result.ok).length,
        failed: results.filter((result) => !result.ok).length,
      });
    } catch (error) {
      console.error("Push delivery failed:", error);
      return respond(500, { error: "Could not send the push notification" });
    }
  }

  // Direct call.
  const title = String(body.title ?? "").trim();
  const text = String(body.body ?? "").trim();
  const userIds = [...new Set(
    [
      ...(Array.isArray(body.userIds) ? body.userIds : []),
      ...(body.userId ? [body.userId] : []),
    ].map((value) => String(value)).filter(Boolean),
  )];
  if (!title || !text || userIds.length === 0) {
    return respond(400, {
      error: "title, body, and at least one userId are required",
    });
  }

  const directData: Record<string, string> = {};
  for (const [key, value] of Object.entries(body.data ?? {})) {
    if (value !== null && value !== undefined) directData[key] = String(value);
  }

  try {
    const results = await sendPushToUsers(admin, userIds, {
      title,
      body: text,
      data: {
        ...directData,
        type: body.type ?? "general",
        trackerId: body.relatedTrackerId,
      },
    });
    await pruneUnregisteredTokens(admin, results);
    return respond(200, {
      sent: results.filter((result) => result.ok).length,
      failed: results.filter((result) => !result.ok).length,
      results,
    });
  } catch (error) {
    console.error("Push delivery failed:", error);
    return respond(500, { error: "Could not send the push notification" });
  }
});

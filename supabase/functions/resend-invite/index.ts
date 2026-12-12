import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

// Re-sends the "set your password" email to an employee who already has an
// account.
//
// WHY THIS EXISTS: create-employee uses inviteUserByEmail, which fails with
// "A user with this email address has already been registered" once the
// account exists. The invite link is also one-time and expires after an hour,
// so an unopened or re-tapped link leaves the employee stuck. There is no way
// to recover from that in the app today — this function is that way.
//
// It sends a RECOVERY email, not an invite: recovery works for an existing
// user, and the recovery template already links to the invite-redirect relay
// with ?token_hash=...&type=recovery, which lands on the same Set Password
// screen.
const RELAY_URL =
  "https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// Prefer the new secret key dictionary injected by the Supabase runtime and
// fall back to the legacy service_role key for older/local setups.
function getServiceKey(): string | undefined {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (raw) {
    try {
      const keys = JSON.parse(raw) as Record<string, string>;
      if (keys.default) return keys.default;
    } catch (error) {
      console.error("Could not parse SUPABASE_SECRET_KEYS:", error);
    }
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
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

  const token = request.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return respond(401, { error: "Sign in is required" });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: authData, error: authError } = await admin.auth.getUser(token);
  if (authError || !authData.user) {
    return respond(401, { error: "Invalid session" });
  }

  const { data: profile, error: profileError } = await admin
    .from("tracker_users")
    .select("name, role, is_active")
    .eq("auth_user_id", authData.user.id)
    .maybeSingle();
  if (profileError) {
    console.error("Could not read the caller's profile:", profileError);
    return respond(500, { error: "Could not verify admin access" });
  }
  if (profile?.role !== "admin" || profile.is_active !== true) {
    return respond(403, { error: "Admin access required" });
  }

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return respond(400, { error: "Invalid JSON body" });
  }

  const email = String(body.email ?? "").trim().toLowerCase();
  if (!email) {
    return respond(400, { error: "An email address is required" });
  }

  const { data: employee, error: employeeError } = await admin
    .from("tracker_users")
    .select("auth_user_id, name, role, is_active")
    .eq("email", email)
    .maybeSingle();
  if (employeeError) {
    return respond(500, { error: "Could not verify employee account" });
  }
  if (!employee || employee.role !== "employee") {
    return respond(404, { error: "Employee account not found" });
  }
  if (employee.is_active !== true) {
    return respond(409, {
      error: "This account is deactivated. Activate it before resending.",
    });
  }

  // Put the setup flag back so the app routes the employee to the Set
  // Password screen even if a previous password was set.
  const { data: authUser, error: getUserError } =
    await admin.auth.admin.getUserById(employee.auth_user_id);
  if (getUserError || !authUser.user) {
    return respond(500, { error: "Could not read the employee's account" });
  }
  const { error: flagError } = await admin.auth.admin.updateUserById(
    employee.auth_user_id,
    {
      user_metadata: {
        ...authUser.user.user_metadata,
        needs_password_setup: true,
      },
    },
  );
  if (flagError) {
    return respond(500, { error: "Could not prepare the employee's account" });
  }

  const { error: sendError } = await admin.auth.resetPasswordForEmail(email, {
    redirectTo: RELAY_URL,
  });
  if (sendError) {
    return respond(400, {
      error: sendError.message || "Could not send the email",
    });
  }

  const { error: auditError } = await admin.from("tracker_audit_logs").insert({
    admin_id: authData.user.id,
    admin_name: profile.name,
    action: "resend_invite",
    details: `Resent the set-password link to ${email}`,
    target_id: employee.auth_user_id,
  });
  if (auditError) {
    console.error("Could not record the resend in the audit log:", auditError);
  }

  return respond(200, { email, sent: true });
});

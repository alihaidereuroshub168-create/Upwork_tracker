import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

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

  const employeeId = String(body.employeeId ?? "").trim();
  if (!employeeId || employeeId === authData.user.id) {
    return respond(400, { error: "A valid employee ID is required" });
  }

  const { data: employee, error: employeeError } = await admin
    .from("tracker_users")
    .select("name, role")
    .eq("auth_user_id", employeeId)
    .maybeSingle();
  if (employeeError) {
    return respond(500, { error: "Could not verify employee account" });
  }
  if (!employee || employee.role !== "employee") {
    return respond(404, { error: "Employee account not found" });
  }

  const { data: sessions, error: sessionError } = await admin
    .from("tracker_sessions")
    .select("id")
    .eq("employee_id", employeeId)
    .limit(1);
  if (sessionError) {
    return respond(500, { error: "Could not check employee session history" });
  }
  const { data: requests, error: requestError } = await admin
    .from("tracker_requests")
    .select("id")
    .eq("employee_id", employeeId)
    .limit(1);
  if (requestError) {
    return respond(500, { error: "Could not check employee request history" });
  }
  if ((sessions?.length ?? 0) > 0 || (requests?.length ?? 0) > 0) {
    return respond(409, {
      error:
        "This account has tracker history that must be preserved. Deactivate it instead.",
    });
  }

  const { data: assignedTrackers, error: assignmentError } = await admin
    .from("asset_trackers")
    .select("id")
    .eq("assigned_to_employee_id", employeeId)
    .limit(1);
  if (assignmentError) {
    return respond(500, { error: "Could not check employee tracker assignments" });
  }
  if ((assignedTrackers?.length ?? 0) > 0) {
    return respond(409, {
      error: "This account still has a tracker assignment. Deactivate it instead.",
    });
  }

  const { error: auditError } = await admin.from("tracker_audit_logs").insert({
    admin_id: authData.user.id,
    admin_name: profile.name,
    action: "remove_employee",
    details: `Requested removal of employee account ${employeeId}`,
    target_id: employeeId,
  });
  if (auditError) {
    return respond(500, { error: "Could not record the administrative action" });
  }

  const { error: deleteError } = await admin.auth.admin.deleteUser(employeeId);
  if (deleteError) {
    return respond(500, { error: "Could not remove employee account" });
  }

  return respond(200, { removed: true });
});

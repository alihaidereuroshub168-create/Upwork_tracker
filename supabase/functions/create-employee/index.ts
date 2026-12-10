import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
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

  const name = String(body.name ?? "").trim();
  const email = String(body.email ?? "").trim().toLowerCase();
  const department = String(body.department ?? "").trim();
  const phone = String(body.phone ?? "").trim();
  if (!name || !email || !department) {
    return respond(400, { error: "Name, email, and department are required" });
  }

  const { data: invited, error: inviteError } =
    await admin.auth.admin.inviteUserByEmail(email, {
      data: { name, department, needs_password_setup: true },
      // The email link lands on the app's Set Password screen, where the
      // employee chooses a password after Supabase exchanges the link
      // tokens for a session.
      redirectTo: "https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect",
    });
  if (inviteError || !invited.user) {
    return respond(400, {
      error: inviteError?.message ?? "Could not invite employee",
    });
  }

  const { error: insertError } = await admin.from("tracker_users").insert({
    auth_user_id: invited.user.id,
    email,
    name,
    role: "employee",
    department,
    phone,
    is_active: true,
  });
  if (insertError) {
    const { error: deleteError } =
      await admin.auth.admin.deleteUser(invited.user.id);
    if (deleteError) {
      console.error("Could not roll back invited employee:", deleteError);
    }
    return respond(500, { error: "Could not create employee profile" });
  }

  await admin.from("tracker_audit_logs").insert({
    admin_id: authData.user.id,
    admin_name: profile.name,
    action: "create_employee",
    details: `Created employee account for ${email}`,
    target_id: invited.user.id,
  });

  return respond(201, {
    id: invited.user.id,
    email,
    name,
    role: "employee",
    invitationSent: true,
  });
});

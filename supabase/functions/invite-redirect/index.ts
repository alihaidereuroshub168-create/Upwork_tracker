// Invite / password-reset link relay.
//
// WHY THIS EXISTS: Supabase's /auth/v1/verify normally redirects to the
// custom scheme with the tokens in the URL FRAGMENT
// (com.example.tracker_app_ui_only://set-password#access_token=...&type=invite).
// Fragments never reach Android intents (the OS strips everything after
// '#') and Gmail strips them too, so the app can never complete sign-in
// from that link.
//
// Instead, the Invite user / Reset password email templates in
// supabase/templates/ link HERE with ?token_hash=...&type=... . This
// function redirects the browser to the app. token_hash + type ride in
// the QUERY string, which Android delivers intact; the app exchanges it
// for a session via verifyOTP — exactly once.
//
// IMPORTANT: do NOT call /auth/v1/verify here. Verifying a token_hash
// CONSUMES the one-time token, so any later verify (the app's) fails
// with "Email link is invalid or has expired". Forward untouched.
//
// The default Supabase email template (which goes through
// /auth/v1/verify first) cannot work on this project: whatever it
// redirects with (fragment tokens or a PKCE ?code= created by a
// different client) is either lost or unexchangeable by the app. That
// is why the custom templates are required — see README "Employee
// invitations".
const APP_SCHEME = "com.example.tracker_app_ui_only";
const APP_PACKAGE = "com.example.tracker_app_ui_only";
const RELAY_URL =
  "https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect";

function textPage(body: string, status = 200) {
  return new Response(body, {
    status,
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

Deno.serve(async (request: Request) => {
  const url = new URL(request.url);
  const type = url.searchParams.get("type") ?? "invite";

  // Plain-text fallback page — the only page type the *.supabase.co
  // domain can serve (text/html is rewritten). Shown when Chrome
  // follows browser_fallback_url, for direct visits, and when the link
  // arrives without a usable token.
  if (url.searchParams.get("fallback") === "1") {
    const reason = url.searchParams.get("reason");
    const message = reason === "expired"
      ? "This link is invalid or has expired. Ask your admin to send a new " +
        "invitation, then open the new link on this phone."
      : "Open this link on the phone with the Upwork Tracker app installed, " +
        "then tap the email link again.";
    return textPage(message);
  }

  const tokenHash = url.searchParams.get("token_hash");
  const code = url.searchParams.get("code");
  const accessToken = url.searchParams.get("access_token");
  const refreshToken = url.searchParams.get("refresh_token");

  // No credentials at all means the email still uses Supabase's default
  // template. Launching the app would open Set Password without a
  // session, so show an actionable message instead.
  if (!tokenHash && !code && !accessToken) {
    return textPage(
      "This invitation link could not be completed. Ask your admin to " +
        "resend the invitation, then open the new link on this phone.",
      400,
    );
  }

  // Build manually — Deno's URL parser rejects dotted custom schemes.
  // The query string sits BEFORE the #Intent fragment, and Android
  // delivers it to the app as the intent data URI (app scheme form).
  const params = new URLSearchParams();
  if (tokenHash) params.set("token_hash", tokenHash);
  if (code) params.set("code", code);
  if (accessToken) params.set("access_token", accessToken);
  if (refreshToken) params.set("refresh_token", refreshToken);
  params.set("type", type);

  const fallback =
    `${RELAY_URL}?fallback=1&type=${encodeURIComponent(type)}`;
  const intentUri =
    `intent://set-password?${params.toString()}` +
    `#Intent;scheme=${APP_SCHEME};package=${APP_PACKAGE}` +
    `;S.browser_fallback_url=${encodeURIComponent(fallback)};end`;

  return new Response(null, {
    status: 302,
    headers: { Location: intentUri, "Cache-Control": "no-store" },
  });
});

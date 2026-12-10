// Invite-link relay.
//
// WHY THIS EXISTS: Supabase's /auth/v1/verify returns a 303 to
//   com.example.tracker_app_ui_only://set-password#access_token=...&type=invite
// The tokens live in the URL FRAGMENT. Fragments never reach Android
// intents (the OS strips everything after '#'), and Gmail strips them
// too — so the app can never complete sign-in from that link, and the
// browser just shows an error page.
//
// Instead, email links point HERE with ?token_hash=...&type=... (see
// templates/invite.html / recovery.html). This function redirects the
// browser to the app. token_hash + type ride in the QUERY string,
// which Android delivers intact; the APP exchanges it for a session
// via verifyOTP — exactly once.
//
// IMPORTANT: do NOT call /auth/v1/verify here. Verifying a token_hash
// CONSUMES the one-time token, so any later verify (the app's) fails
// with "Email link is invalid or has expired". Forward untouched.
//
// TWO DELIVERY ATTEMPTS FAILED ON-DEVICE (Infinix X6853, Android 16,
// Chrome), do not retry them:
//   1. 303 with Location = the custom scheme: Chrome rendered a blank
//      page and never fired the Android intent; the app never started.
//   2. 200 landing page whose JS does window.location = custom scheme:
//      Supabase rewrites text/html to text/plain on the default
//      *.supabase.co domain, so Chrome shows the raw HTML source and
//      the script never runs (docs: "HTML content is not supported…
//      GET requests that return text/html will be rewritten").
//
// CURRENT APPROACH: 302 to an Android intent:// URI, the mechanism
// Chrome itself uses to launch apps from web pages. Android parses it
// and delivers data = com.example.tracker_app_ui_only://set-password
// ?token_hash=…&type=… to our MainActivity; MainActivity + app_links
// forward it to Dart, which verifyOTPs the token_hash exactly once.
const APP_SCHEME = "com.example.tracker_app_ui_only";
const APP_PACKAGE = "com.example.tracker_app_ui_only";
const RELAY_URL =
  "https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect";

Deno.serve(async (request: Request) => {
  const url = new URL(request.url);
  const type = url.searchParams.get("type") ?? "invite";

  // Fallback target (app not installed / no Android): a plain-text
  // page — the only page type this domain can serve. Served when
  // Chrome follows browser_fallback_url, and for direct visits.
  if (url.searchParams.get("fallback") === "1") {
    return new Response(
      "Open this invite link on the phone with the " +
        "Upwork Tracker app installed, then tap the email link again.",
      { headers: { "Content-Type": "text/plain; charset=utf-8" } },
    );
  }

  const tokenHash = url.searchParams.get("token_hash");

  // Build manually — Deno's URL parser rejects dotted custom schemes.
  // The query string sits BEFORE the #Intent fragment, and Android
  // delivers it to the app as the intent data URI (app scheme form).
  const query = tokenHash
    ? `?token_hash=${encodeURIComponent(tokenHash)}` +
      `&type=${encodeURIComponent(type)}`
    : `?type=${encodeURIComponent(type)}`;
  const fallback =
    `${RELAY_URL}?fallback=1&type=${encodeURIComponent(type)}`;
  const intentUri =
    `intent://set-password${query}` +
    `#Intent;scheme=${APP_SCHEME};package=${APP_PACKAGE}` +
    `;S.browser_fallback_url=${encodeURIComponent(fallback)};end`;

  return new Response(null, {
    status: 302,
    headers: { Location: intentUri },
  });
});

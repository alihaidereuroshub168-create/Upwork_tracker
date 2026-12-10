// Shared Firebase Cloud Messaging sender for the Edge Functions.
//
// The app saves a Firebase Installation ID (FID) from
// firebase_messaging's onRegistered stream into `tracker_fcm_tokens`.
// FCM HTTP v1 now targets that ID with the `fid` field (`token` is
// deprecated but still accepts FIDs during the transition).
//
// Sending needs a Google OAuth2 access token minted from a Firebase
// service account. Create the account JSON in Firebase Console ->
// Project settings -> Service accounts, then set these Edge Function
// secrets:
//   FCM_PROJECT_ID     e.g. upworktracker-55fc1
//   FCM_CLIENT_EMAIL   client_email from the JSON
//   FCM_PRIVATE_KEY    private_key from the JSON (keep the \n escapes)
import { type SupabaseClient } from "npm:@supabase/supabase-js@2";

const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token";

let cachedAccessToken: { value: string; expiresAt: number } | null = null;

export function getServiceKey(): string | undefined {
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

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function encodeJson(value: unknown): string {
  return base64UrlEncode(new TextEncoder().encode(JSON.stringify(value)));
}

function pemToPkcs8(pem: string): ArrayBuffer {
  const body = pem
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

function requireFcmConfig(): {
  projectId: string;
  clientEmail: string;
  privateKey: string;
} {
  const projectId = Deno.env.get("FCM_PROJECT_ID")?.trim();
  const clientEmail = Deno.env.get("FCM_CLIENT_EMAIL")?.trim();
  const privateKey = Deno.env.get("FCM_PRIVATE_KEY");
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error(
      "FCM credentials are not configured (FCM_PROJECT_ID, " +
        "FCM_CLIENT_EMAIL, FCM_PRIVATE_KEY).",
    );
  }
  return { projectId, clientEmail, privateKey };
}

async function getAccessToken(forceRefresh = false): Promise<string> {
  if (
    !forceRefresh && cachedAccessToken &&
    cachedAccessToken.expiresAt > Date.now() + 60_000
  ) {
    return cachedAccessToken.value;
  }
  const { clientEmail, privateKey } = requireFcmConfig();
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${encodeJson({ alg: "RS256", typ: "JWT" })}.${
    encodeJson({
      iss: clientEmail,
      scope: FCM_SCOPE,
      aud: TOKEN_ENDPOINT,
      iat: now,
      exp: now + 3600,
    })
  }`;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToPkcs8(privateKey),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const assertion = `${unsigned}.${base64UrlEncode(new Uint8Array(signature))}`;

  const response = await fetch(TOKEN_ENDPOINT, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) {
    const text = await response.text();
    throw new Error(`Google token request failed: ${response.status} ${text}`);
  }
  const data = await response.json() as {
    access_token?: string;
    expires_in?: number;
  };
  if (!data.access_token) {
    throw new Error("Google token response did not contain an access token.");
  }
  cachedAccessToken = {
    value: data.access_token,
    expiresAt: Date.now() + (data.expires_in ?? 3600) * 1000,
  };
  return data.access_token;
}

export type PushMessage = {
  title: string;
  body: string;
  /** All values are coerced to strings, as FCM requires. */
  data?: Record<string, string | number | boolean | null | undefined>;
  /** Android notification channel; NotificationService creates this one. */
  channelId?: string;
};

export type SendOptions = {
  /**
   * Ask FCM to validate the target and payload without delivering.
   * Used by the send-push dry-run/test path.
   */
  validateOnly?: boolean;
};

/**
 * Checks that the FCM service-account secrets are present and can mint an
 * OAuth2 access token. Throws with a readable message when they cannot.
 * Always requests a fresh token so a rotated/revoked key is detected.
 */
export async function validateFcmCredentials(): Promise<void> {
  requireFcmConfig();
  await getAccessToken(true);
}

export type SendResult = {
  fid: string;
  ok: boolean;
  status: number;
  error?: string;
};

/** Sends one push to one Firebase Installation ID. */
export async function sendPushToFid(
  fid: string,
  message: PushMessage,
  options: SendOptions = {},
): Promise<SendResult> {
  const { projectId } = requireFcmConfig();
  const accessToken = await getAccessToken();

  const data: Record<string, string> = {};
  for (const [key, value] of Object.entries(message.data ?? {})) {
    if (value !== null && value !== undefined) data[key] = String(value);
  }

  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        ...(options.validateOnly ? { validate_only: true } : {}),
        message: {
          fid,
          notification: { title: message.title, body: message.body },
          data,
          android: {
            priority: "HIGH",
            notification: {
              channel_id: message.channelId ?? "tracker_reminders",
              sound: "default",
            },
          },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    },
  );

  if (response.ok) return { fid, ok: true, status: response.status };
  const text = await response.text();
  return { fid, ok: false, status: response.status, error: text.slice(0, 500) };
}

/**
 * Every stored Firebase Installation ID for [userIds], de-duplicated.
 * Used by the push sender and by the send-push test path.
 */
export async function getFidsForUsers(
  admin: SupabaseClient,
  userIds: string[],
): Promise<string[]> {
  if (userIds.length === 0) return [];
  const { data, error } = await admin
    .from("tracker_fcm_tokens")
    .select("token")
    .in("user_id", userIds);
  if (error) throw error;
  return [...new Set(
    ((data ?? []) as { token: string }[])
      .map((row) => row.token)
      .filter((value) => Boolean(value)),
  )];
}

/**
 * Sends [message] to every stored installation ID for [userIds].
 * Returns the per-FID results so callers can prune stale IDs (404).
 */
export async function sendPushToUsers(
  admin: SupabaseClient,
  userIds: string[],
  message: PushMessage,
): Promise<SendResult[]> {
  const fids = await getFidsForUsers(admin, userIds);
  return Promise.all(fids.map((fid) => sendPushToFid(fid, message)));
}

/** Deletes installation IDs FCM reports as no longer registered. */
export async function pruneUnregisteredTokens(
  admin: SupabaseClient,
  results: SendResult[],
): Promise<void> {
  const stale = results
    .filter((result) => !result.ok && result.status === 404)
    .map((result) => result.fid);
  if (stale.length === 0) return;
  const { error } = await admin
    .from("tracker_fcm_tokens")
    .delete()
    .in("token", stale);
  if (error) console.error("Could not prune stale FCM IDs:", error);
}

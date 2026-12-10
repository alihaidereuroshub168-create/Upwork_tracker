// Backend configuration for Upwork Tracker.
//
// SUPABASE = the backend (database + auth).
// FIREBASE = notifications only (FCM). Firebase options live in
// lib/firebase_options.dart, which is created by `flutterfire configure`
// — do NOT write that file by hand.
//
// HOW TO GET THE PUBLISHABLE KEY:
//   Supabase Dashboard (https://supabase.com/dashboard) -> open project
//   "Upwork_Tracker" -> Settings (gear icon) -> API Keys -> copy the
//   "Publishable" key (it starts with sb_publishable_...) and paste it
//   below, replacing PASTE_YOUR_PUBLISHABLE_KEY_HERE.
//   NEVER paste the Secret key (sb_secret_...) or the service_role key
//   here — those bypass row level security and must never ship in an app.
class BackendConfig {
  static const supabaseUrl = 'https://pzluouqbuyobpfslheom.supabase.co';
  static const supabasePublishableKey = 'sb_publishable_X7WmG3uYXzBvry_Gg-d-ZA_Q7etXKz2';
}

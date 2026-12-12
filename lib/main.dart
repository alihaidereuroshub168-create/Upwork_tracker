// Upwork Tracker — entry point.
//
// ARCHITECTURE:
//   Supabase = the backend (database + auth). Initialized first, because
//   Supabase.initialize restores the saved session before it returns.
//   Firebase = notifications ONLY (FCM). Initialized with the options
//   from lib/firebase_options.dart.
//
// REQUIRED FIRST — before this file can compile:
//   1. lib/backend_config.dart must hold your Supabase publishable key
//      (paste it there — see that file for where to copy it from).
//   2. lib/firebase_options.dart must exist — it is created by
//      `flutterfire configure` (see README step 2). Do NOT write it
//      by hand.
//   3. google-services.json must be in android/app/ (see README step 1).
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_links/app_links.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_routes.dart';
import 'backend_config.dart';
import 'firebase_options.dart';
import 'models/app_user.dart';
import 'models/tracker_session.dart';
import 'providers/providers.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/employee/available_trackers_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/auth/set_password_screen.dart';
import 'theme/app_theme.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
}

/// True while the current session came from an invite or password-reset
/// email link, so the user must set a password before entering the app.
/// Set from the deep-link / auth listeners in _ReminderWiring, read by
/// _RootDecider (which shows the Set Password screen directly instead
/// of pushing a route — pushing raced the navigator on cold start),
/// and cleared once the Set Password screen saves the new password.
final ValueNotifier<bool> passwordSetupRequired = ValueNotifier<bool>(false);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Supabase backend (database + auth).
  // `publishableKey` is the correct parameter name for supabase_flutter
  // 2.18 (verified against the official docs). The legacy `anonKey`
  // parameter is deprecated. Never use the secret/service_role key here.
  await Supabase.initialize(
    url: BackendConfig.supabaseUrl,
    publishableKey: BackendConfig.supabasePublishableKey,
  );

  // Firebase for notifications only (FCM).
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  runApp(const ProviderScope(child: TrackerApp()));
}

class TrackerApp extends ConsumerWidget {
  const TrackerApp({super.key});

  static const teal = Color(0xFF0F766E);
  static const bg = Color(0xFFF7F9FC);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Upwork Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // No initialRoute here: _RootDecider picks the first screen from
      // the login state. All named routes still work via AppRoutes.
      home: const _ReminderWiring(child: _RootDecider()),
      navigatorKey: _DeepLinkNavigator.navigatorKey,
      routes: AppRoutes.routes,
    );
  }
}

/// Decides the first screen from the login state:
///   - still checking login  -> loading spinner
///   - signed out            -> Role Selection
///   - signed in, admin      -> Admin Dashboard
///   - signed in, employee   -> Employee Dashboard
class _RootDecider extends ConsumerWidget {
  const _RootDecider();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Both providers are watched unconditionally at the top of build
    // (Riverpod rule: never watch inside a branch or callback).
    final authState = ref.watch(authStateProvider);
    final profile = ref.watch(currentAppUserProvider);

    return ValueListenableBuilder<bool>(
      valueListenable: inviteLinkError,
      builder: (context, linkFailed, _) {
        if (linkFailed) return const _InviteLinkErrorScreen();
        return ValueListenableBuilder<bool>(
          valueListenable: passwordSetupRequired,
          builder: (context, setupRequired, _) {
            // Invited employees carry needs_password_setup=true in their
            // user metadata (set by create-employee); show Set Password
            // BEFORE any dashboard until they choose a password. The
            // passwordSetupRequired flag additionally covers recovery
            // links, whose metadata may not carry the flag.
            final signedInUser = authState.value;
            final needsPasswordSetup =
                signedInUser?.userMetadata?['needs_password_setup'] == true;
            if (setupRequired || needsPasswordSetup) {
              return const SetPasswordScreen();
            }
            return authState.when(
              loading: () => const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              ),
              error: (Object _, StackTrace __) => const RoleSelectionScreen(),
              data: (supabaseUser) {
                if (supabaseUser == null) return const RoleSelectionScreen();

                return profile.when(
                  loading: () => const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  ),
                  error: (Object _, StackTrace __) =>
                      const RoleSelectionScreen(),
                  data: (AppUser? appUser) {
                    if (appUser == null) return const RoleSelectionScreen();
                    if (appUser.isAdmin) return const AdminDashboardScreen();
                    // Employees have two tracker screens; Screen 1 is root.
                    return const AvailableTrackersScreen();
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Shown when an invite/reset link's token_hash could not be exchanged
/// (invalid or expired). Tells the user to ask the admin for a new
/// invite and offers a way back to Role Selection.
class _InviteLinkErrorScreen extends StatelessWidget {
  const _InviteLinkErrorScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Link expired')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.link_off, size: 64, color: Color(0xFF0F766E)),
            const SizedBox(height: 16),
            const Text(
              'This invite link is invalid or has expired.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Please ask your admin to send you a new invite, then tap '
              'the link in that email.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => inviteLinkError.value = false,
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Holds the app's [Navigator] state so code outside the widget tree
/// (the auth-event listener below) can open the Set Password screen
/// when an invite/recovery deep link arrives.
class _DeepLinkNavigator {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
}

/// True when [uri] is a Supabase email-link callback back into this app
/// (invite or password reset).
///
/// supabase_flutter 2.18 uses the PKCE flow by default, so the return
/// link is `com.example.tracker_app_ui_only://set-password?code=...`
/// with NO `type` parameter (the older implicit flow put
/// `#access_token=...&type=invite` in the fragment). The earlier code
/// required `type` and therefore ignored every real PKCE link — the
/// session got exchanged but the Set Password screen never opened.
/// So: our scheme + set-password host, carrying a `code` (PKCE query)
/// or `access_token` (implicit fragment/query), is the signal.
const _appDeepLinkScheme = 'com.example.tracker_app_ui_only';

/// Parses a link that uses the app's custom scheme.
///
/// Dart's [Uri] follows RFC 3986, which does NOT allow underscores in a
/// scheme, so `Uri.tryParse('com.example.tracker_app_ui_only://…')`
/// returns null even though Android accepts the scheme and delivers the
/// link. That made every invite/reset link silently do nothing on-device.
/// Fall back to an RFC-valid placeholder scheme so the host/query parse
/// correctly; the rest of the app only cares about the parsed parts.
Uri? _parseAppLink(String raw) {
  final direct = Uri.tryParse(raw);
  if (direct != null) return direct;
  const prefix = '$_appDeepLinkScheme://';
  if (!raw.toLowerCase().startsWith(prefix)) return null;
  return Uri.tryParse('trackerapp://${raw.substring(prefix.length)}');
}

bool _isAuthCallbackLink(Uri uri) {
  if (uri.scheme != _appDeepLinkScheme && uri.scheme != 'trackerapp') {
    return false;
  }
  if (uri.host != 'set-password') return false;
  final fragmentParams = Uri.splitQueryString(uri.fragment);
  bool has(String key) =>
      uri.queryParameters.containsKey(key) || fragmentParams.containsKey(key);
  // token_hash: the relay edge function forwards it in the query so
  // it survives Android intent delivery (unlike fragment tokens).
  return has('code') || has('access_token') || has('token_hash') || has('type');
}

/// Token hashes already exchanged (or in flight) in this app run.
/// The same link can arrive through several channels (native channel,
/// app_links initial link, app_links stream); `token_hash` is
/// one-time, so `verifyOTP` must NEVER be called twice for it — the
/// second call would fail with otp_expired and could race/lose the
/// first call's session.
final Set<String> _exchangedTokenHashes = <String>{};

/// Set when a token_hash exchange fails (invalid/expired link), so
/// _RootDecider can show an error screen telling the user to ask the
/// admin for a new invite instead of silently dropping them on Role
/// Selection (which looks like "nothing happened").
final ValueNotifier<bool> inviteLinkError = ValueNotifier<bool>(false);

/// Exchanges a relayed `?token_hash=...&type=...` link for a session.
/// Returns true once a session exists.
Future<bool> _exchangeTokenHash(Uri uri) async {
  final tokenHash = uri.queryParameters['token_hash'];
  final type = uri.queryParameters['type'];
  if (tokenHash == null || tokenHash.isEmpty) {
    // Nothing to exchange here (PKCE ?code= links are exchanged by
    // supabase_flutter itself). A newly tapped link is a fresh attempt,
    // so clear a previous failure instead of keeping the error screen.
    inviteLinkError.value = false;
    return false;
  }
  // Dedupe BEFORE verifying: the first caller claims the token, every
  // duplicate delivery (initial link + stream + native channel) is
  // ignored. The set lives for the app run; a re-delivered link after
  // a failed exchange also lands here, but by then the token is
  // burned server-side anyway, so retrying could never succeed.
  if (!_exchangedTokenHashes.add(tokenHash)) {
    debugPrint('[SetPassword] duplicate link ignored (already exchanged)');
    return Supabase.instance.client.auth.currentSession != null;
  }
  // A link we have not tried before: clear the previous failure so a
  // re-sent invite can open Set Password. inviteLinkError is otherwise
  // sticky for the whole app run, which made a fresh link look expired.
  inviteLinkError.value = false;
  try {
    final otpType = switch (type) {
      'recovery' => OtpType.recovery,
      'email' => OtpType.email,
      'signup' => OtpType.signup,
      'invite' || 'magiclink' => OtpType.invite,
      _ => OtpType.invite,
    };
    await Supabase.instance.client.auth.verifyOTP(
      tokenHash: tokenHash,
      type: otpType,
    );
    debugPrint('[SetPassword] token_hash exchanged, session: '
        '${Supabase.instance.client.auth.currentSession != null}');
    return Supabase.instance.client.auth.currentSession != null;
  } catch (e) {
    debugPrint('[SetPassword] token_hash exchange failed: $e');
    inviteLinkError.value = true;
    return false;
  }
}

/// Sets up notifications once, then shows its child.
/// - asks for notification permission,
/// - saves this device's FCM token (once per signed-in user),
/// - "Still Using"  -> confirm the session + start the NEXT reminder,
/// - "Finished"     -> release the employee's own active session.
class _ReminderWiring extends ConsumerStatefulWidget {
  final Widget child;
  const _ReminderWiring({required this.child});

  @override
  ConsumerState<_ReminderWiring> createState() => _ReminderWiringState();
}

class _ReminderWiringState extends ConsumerState<_ReminderWiring> {
  String? _scheduledSessionId;
  int? _scheduledInterval;

  /// Last signed-in account these providers were built for. Their streams are
  /// not autoDispose, so after a sign-out/sign-in on one device they would
  /// keep the previous account's rows (and never refetch). Reset them when
  /// the account changes so the new user sees their own reservations.
  String? _lastUserId;

  /// True while a Set Password route is already on the navigator, so the
  /// same link arriving through several channels only opens one screen.
  bool _setPasswordRouteOpen = false;

  /// Same guard for screens opened by tapping a push notification.
  bool _pushRouteOpen = false;

  /// Guards the "notifications are off" dialog so it opens at most once
  /// per app run and never stacks on itself.
  bool _notificationPromptShown = false;
  bool _notificationPromptOpen = false;

  /// Opens [route] from a notification tap, ignoring duplicate taps that
  /// arrive from several channels (FCM initial message + opened stream).
  void _openFromPush(String route) {
    final navigator = _DeepLinkNavigator.navigatorKey.currentState;
    if (navigator == null || _pushRouteOpen) return;
    _pushRouteOpen = true;
    navigator.pushNamed(route).whenComplete(() => _pushRouteOpen = false);
  }

  /// Opens the Set Password screen for the session that an invite or
  /// password-reset link just created.
  ///
  /// COLD start: the navigator may not exist yet, so flag it and let
  /// _RootDecider render the screen as the root content.
  ///
  /// WARM start: the app reopens where the user left it, so the navigator
  /// still holds the previous stack. _RootDecider is only the ROOT route —
  /// a dashboard or employee list pushed on top of it hides the screen it
  /// returns, which is why tapping a link on a running app looked like
  /// "nothing happened". Push the screen over that stack instead.
  void _openSetPassword() {
    debugPrint('[SetPassword] email-link session detected, '
        'showing Set Password screen');
    final navigator = _DeepLinkNavigator.navigatorKey.currentState;
    if (navigator == null) {
      passwordSetupRequired.value = true;
      return;
    }
    if (_setPasswordRouteOpen) return;
    _setPasswordRouteOpen = true;
    navigator
        .pushNamed(AppRoutes.setPassword)
        .whenComplete(() => _setPasswordRouteOpen = false);
  }

  @override
  void initState() {
    super.initState();
    // The profile stream may already hold a user by the first frame; the
    // listener in build covers the slower case.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybePromptForNotifications(),
    );
    // Invite / password-reset deep links: supabase_flutter exchanges the
    // link's tokens for a session and fires signedIn (invite) or
    // passwordRecovery (reset). The invite type is detected from the
    // incoming URI itself (it carries type=invite / type=recovery in the
    // fragment), because both events look alike otherwise. The listener
    // lives here because this widget wraps the whole app and is created
    // before any screen.
    void handleLink(Uri? uri, String source) {
      debugPrint('[SetPassword] $source: $uri');
      if (uri == null) return;
      if (!_isAuthCallbackLink(uri)) return;
      // Relayed links carry ?token_hash= in the query: exchange it for
      // a session first so updateUser works. Opening the screen is
      // immediate either way; the auth listener below also opens it
      // when the exchange fires passwordRecovery / signedIn.
      _exchangeTokenHash(uri);
      _openSetPassword();
    }

    // Primary channel: MainActivity captures the VIEW intent before
    // FlutterActivity's intent verification can sanitize it (which
    // left app_links' getInitialLink permanently null on Flutter 3.50).
    const deepLinkChannel = MethodChannel(
      'com.example.tracker_app_ui_only/deep_link',
    );
    deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        handleLink(_parseAppLink('${call.arguments}'), 'nativeChannel');
      }
    });
    deepLinkChannel.invokeMethod<String>('getInitialLink').then((link) {
      handleLink(link == null ? null : _parseAppLink(link), 'nativeInitial');
    }).catchError((Object e) {
      debugPrint('[SetPassword] native getInitialLink failed: $e');
      return null;
    });

    // Fallback: app_links stream (covers anything MainActivity missed).
    final appLinks = AppLinks();
    appLinks.uriLinkStream
        .listen((Uri? uri) => handleLink(uri, 'uriLinkStream'));
    appLinks.getInitialLink().then(
          (Uri? uri) => handleLink(uri, 'appLinksInitial'),
        );
    Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      debugPrint('[SetPassword] auth event: ${state.event}');
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _openSetPassword();
      } else if (state.event == AuthChangeEvent.signedIn) {
        // Invites fire signedIn (not passwordRecovery). Two reliable
        // signals:- the user still carries the needs_password_setup
        //   metadata flag the create-employee function set, or
        // - the account has never signed in before this link session.
        final user = state.session?.user;
        if (user == null) return;
        final needsSetup = user.userMetadata?['needs_password_setup'] == true;
        final neverSignedIn =
            user.emailConfirmedAt != null && user.lastSignInAt == null;
        if (needsSetup || neverSignedIn) {
          _openSetPassword();
        }
      }
    });
    final notifications = ref.read(notificationServiceProvider);
    // Callbacks must be set BEFORE init(): init() consumes a push that
    // launched the app from a terminated state.
    // Delete this device's push token while the session is still valid:
    // tracker_fcm_tokens allows DELETE only for the authenticated role,
    // so doing it after sign-out fails with 42501.
    ref.read(authServiceProvider).beforeSignOut = () async {
      await ref.read(notificationServiceProvider).handleSignedOut();
    };
    notifications.onOpenSession = (_) {
      _openFromPush(AppRoutes.usageConfirmation);
    };
    notifications.onOpenNotifications = () {
      _openFromPush(AppRoutes.notifications);
    };
    notifications.init();
    notifications.onStillUsing = (String sessionId) async {
      final store = ref.read(supabaseServiceProvider);
      await store.confirmStillUsing(sessionId);
      // Start the next reminder for the same session.
      final session = await store.getSession(sessionId);
      if (session != null && session.isActive) {
        notifications.scheduleConfirmationReminder(
          sessionId: session.id,
          trackerId: session.trackerId,
          intervalMinutes: ref.read(reminderIntervalProvider).value ?? 60,
        );
      }
    };
    notifications.onFinished = (String sessionId) async {
      final store = ref.read(supabaseServiceProvider);
      final session = await store.getSession(sessionId);
      if (session == null || !session.isActive) return;
      notifications.cancelReminder(sessionId);
      await store.releaseTracker(
        sessionId: session.id,
        releasedByAdmin: false,
      );
    };
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentAppUserProvider).value;
    final activeSessionProvider = myActiveSessionProvider(user?.id ?? '');
    ref.listen(reminderIntervalProvider, (_, next) {
      next.whenData((minutes) {
        final session = ref.read(activeSessionProvider).value;
        if (session != null) {
          _syncReminder(session, intervalMinutes: minutes);
        }
      });
    });
    ref.listen(
      activeSessionProvider,
      (_, next) {
        next.whenData((session) {
          _syncReminder(session);
        });
      },
    );

    // Save the FCM token whenever a user signs in (or the app starts
    // with a restored session). NotificationService ignores repeats for
    // the same user.
    ref.listen(currentAppUserProvider, (previous, AsyncValue<AppUser?> next) {
      final userId = next.value?.id;
      if (_lastUserId != userId) {
        _lastUserId = userId;
        _resetAccountScopedProviders();
      }
      next.whenData((appUser) {
        final notifications = ref.read(notificationServiceProvider);
        if (appUser != null) {
          notifications.saveFcmToken(appUser.id);
          _maybePromptForNotifications();
        } else {
          // Signed out: stop this device receiving the previous user's
          // notifications.
          notifications.handleSignedOut();
        }
      });
    });
    return widget.child;
  }

  /// If the OS has notifications switched off for this app, show one dialog
  /// offering to enable them. When Android no longer displays the permission
  /// dialog (denied twice) the Enable button opens the system settings page.
  Future<void> _maybePromptForNotifications() async {
    if (_notificationPromptShown || _notificationPromptOpen) return;
    if (!mounted) return;
    if (ref.read(currentAppUserProvider).value == null) return;
    final notifications = ref.read(notificationServiceProvider);
    if (await notifications.areNotificationsEnabled()) return;
    if (!mounted || _notificationPromptShown || _notificationPromptOpen) {
      return;
    }
    _notificationPromptOpen = true;
    final enable = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.notifications_off_outlined,
          color: Color(0xFFD97706),
          size: 30,
        ),
        title: const Text('Notifications are off'),
        content: const Text(
          'Turn on notifications so you do not miss tracker requests, '
          'releases and usage reminders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
    _notificationPromptOpen = false;
    _notificationPromptShown = true;
    if (enable != true) return;
    final granted = await notifications.requestPermission();
    if (!granted) {
      // The OS will not show its own dialog again; send the user to the
      // app's notification settings so they can turn it on manually.
      await notifications.openNotificationSettings();
    }
  }

  /// Drops live data that belongs to the previous account.
  void _resetAccountScopedProviders() {
    ref.invalidate(reservationsProvider);
    ref.invalidate(myRequestsProvider);
    ref.invalidate(holderWantRequestsProvider);
    ref.invalidate(sentWantRequestsProvider);
    ref.invalidate(mySessionsProvider);
    ref.invalidate(myActiveSessionProvider);
    ref.invalidate(myNotificationsProvider);
  }

  void _syncReminder(TrackerSession? session, {int? intervalMinutes}) {
    final interval =
        intervalMinutes ?? ref.read(reminderIntervalProvider).value ?? 60;
    if (session?.id == _scheduledSessionId &&
        (session == null || interval == _scheduledInterval)) {
      return;
    }
    final notifications = ref.read(notificationServiceProvider);
    if (_scheduledSessionId != null) {
      notifications.cancelReminder(_scheduledSessionId!);
    }
    _scheduledSessionId = session?.id;
    _scheduledInterval = session == null ? null : interval;
    if (session != null) {
      notifications.scheduleConfirmationReminder(
        sessionId: session.id,
        trackerId: session.trackerId,
        intervalMinutes: interval,
      );
    }
  }
}

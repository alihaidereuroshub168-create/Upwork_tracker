// NotificationService — push messages (FCM) + in-app usage reminders.
//
// TWO DELIVERY PATHS, on purpose:
//
// 1. SERVER PUSH (works when the app is closed).
//    The `send-due-reminders` Edge Function checks active sessions and
//    sends FCM messages to the Firebase Installation IDs saved in
//    `tracker_fcm_tokens`. This file:
//      - saves this device's installation ID on sign-in,
//      - displays a notification when a push arrives in the foreground
//        (Android does not show FCM notifications while the app is open),
//      - receives the two action buttons ("Still Using" / "Finished"),
//      - routes a tapped push to the right screen (reminder ->
//        Usage Confirmation, anything else -> Notifications).
//
// 2. LOCAL TIMER (only while the app process is alive).
//    The 40/60-minute reminder is also scheduled locally so it fires
//    promptly while the app is running. If the employee never answers,
//    the server-side function notifies the admins after 15 minutes.
//
// IMPORTANT: never end a session automatically. "No response" only
// writes an admin notification; the session stays ACTIVE.
import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'supabase_service.dart';

class NotificationService {
  static const _reminderChannelId = 'tracker_reminders';

  /// Native channel used to open this app's notification settings when the
  /// OS no longer shows the permission dialog (denied twice, or disabled
  /// from the system settings).
  static const _settingsChannel =
      MethodChannel('com.example.tracker_app_ui_only/notifications');

  final FlutterLocalNotificationsPlugin _local;
  final FirebaseMessaging _messaging;
  final SupabaseService _store;

  /// Called when the user taps "Still Using" on a reminder, either on the
  /// local timer notification or on a foreground push.
  /// The app wires this to SupabaseService.confirmStillUsing(sessionId).
  void Function(String sessionId)? onStillUsing;

  /// Called when the user taps "Finished" on a reminder.
  /// The app wires this to SupabaseService.releaseTracker(...).
  void Function(String sessionId)? onFinished;

  /// Called when a reminder notification/push is opened (not via an
  /// action button) so the app can show the Usage Confirmation screen.
  void Function(String sessionId)? onOpenSession;

  /// Called when any other notification/push is opened.
  VoidCallback? onOpenNotifications;

  final Map<String, Timer> _timers = {};
  final Map<String, Timer> _noResponseTimers = {};

  /// Guard so the installation ID is not upserted on every profile emission.
  String? _lastTokenSavedForUser;

  /// The installation ID most recently written for [_lastTokenSavedForUser],
  /// kept so sign-out can remove exactly that row.
  String? _lastSavedToken;

  StreamSubscription<String>? _tokenRefreshSub;

  bool _initialized = false;

  NotificationService({
    FlutterLocalNotificationsPlugin? local,
    FirebaseMessaging? messaging,
    required SupabaseService store,
  })  : _local = local ?? FlutterLocalNotificationsPlugin(),
        _messaging = messaging ?? FirebaseMessaging.instance,
        _store = store;

  /// Call once at app start (in main.dart). Asks for permission on
  /// Android 13+ and iOS, registers the action-button handler, and starts
  /// listening for foreground pushes and notification taps.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    const androidSettings = AndroidInitializationSettings('ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _local.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
    );

    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    // Create the channel up front. FCM falls back to a generic channel if
    // this is missing, and the default channel id in AndroidManifest.xml
    // points here.
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _reminderChannelId,
        'Tracker reminders',
        description: 'Usage reminders and tracker updates',
        importance: Importance.high,
      ),
    );
    await android?.requestNotificationsPermission();
    await _messaging.requestPermission();

    // Android only auto-displays FCM notifications while the app is in the
    // background; foreground messages must be shown by the app itself.
    FirebaseMessaging.onMessage.listen((message) {
      debugPrint('[Push] foreground message: ${message.messageId} '
          'type=${message.data['type']}');
      _showPush(message);
    });
    // Tapped while the app was in the background.
    FirebaseMessaging.onMessageOpenedApp.listen(_handlePushOpen);
    // Tapped while the app was terminated. The navigator does not exist
    // during initState, so wait for the first frame.
    final initial = await _messaging.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handlePushOpen(initial);
      });
    }
  }

  /// Whether the OS currently allows this app to post notifications.
  /// Returns true when the platform cannot be queried, so the app never
  /// nags on unsupported platforms.
  Future<bool> areNotificationsEnabled() async {
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      try {
        return await android.areNotificationsEnabled() ?? true;
      } catch (error) {
        debugPrint('[Push] could not read notification state: $error');
        return true;
      }
    }
    final ios = _local.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      try {
        final permissions = await ios.checkPermissions();
        return permissions?.isEnabled ?? true;
      } catch (error) {
        debugPrint('[Push] could not read notification state: $error');
        return true;
      }
    }
    return true;
  }

  /// Asks the OS for notification permission again (Android 13+ / iOS).
  /// Returns whether notifications are enabled afterwards. On Android the
  /// dialog is only shown while the user has not permanently denied it —
  /// call [openNotificationSettings] when this returns false.
  Future<bool> requestPermission() async {
    var granted = true;
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      try {
        granted = await android.requestNotificationsPermission() ?? granted;
      } catch (error) {
        debugPrint('[Push] Android permission request failed: $error');
        granted = false;
      }
    }
    final ios = _local.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      try {
        granted = await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            granted;
      } catch (error) {
        debugPrint('[Push] iOS permission request failed: $error');
        granted = false;
      }
    }
    try {
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        granted = false;
      }
    } catch (error) {
      debugPrint('[Push] FCM permission request failed: $error');
    }
    return granted && await areNotificationsEnabled();
  }

  /// Opens this app's notification settings screen in the OS settings app.
  Future<void> openNotificationSettings() async {
    try {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    } catch (error) {
      debugPrint('[Push] could not open notification settings: $error');
    }
  }

  void _onNotificationResponse(NotificationResponse response) {
    // Payload format: 'session:<sessionId>' or 'notifications'.
    final payload = response.payload ?? '';
    if (payload.startsWith('session:')) {
      final sessionId = payload.substring('session:'.length);
      if (response.actionId == 'still_using') {
        onStillUsing?.call(sessionId);
      } else if (response.actionId == 'finished') {
        onFinished?.call(sessionId);
      } else {
        onOpenSession?.call(sessionId);
      }
      return;
    }
    if (payload == 'notifications') {
      onOpenNotifications?.call();
    }
  }

  /// Data keys are read in both camelCase and snake_case so the Edge
  /// Functions can send either without breaking the client.
  static String? _dataValue(
      Map<String, dynamic> data, String camel, String snake) {
    final value = data[camel] ?? data[snake];
    return value == null ? null : '$value';
  }

  /// Shows a notification for an FCM message that arrived while the app
  /// is in the foreground.
  Future<void> _showPush(RemoteMessage message) async {
    final data = message.data;
    final type = '${data['type'] ?? ''}';
    final sessionId = _dataValue(data, 'sessionId', 'session_id');
    if (type == 'reminder' && sessionId != null) {
      await _showReminder(
        sessionId: sessionId,
        trackerLabel: _dataValue(data, 'trackerCode', 'tracker_code'),
      );
      return;
    }

    final title = message.notification?.title ??
        _dataValue(data, 'title', 'title') ??
        'Upwork Tracker';
    final body =
        message.notification?.body ?? _dataValue(data, 'body', 'body') ?? '';
    if (body.isEmpty) return;
    // The channel is created in init(); create it again here in case this
    // device lost it (reinstall, cleared app data) and the push would fail.
    final channelReady = await _ensureChannel();
    debugPrint('[Push] showing "$title" (channel ready: $channelReady)');
    await _local.show(
      id: message.messageId?.hashCode ?? DateTime.now().hashCode,
      title: title,
      body: body,
      payload: 'notifications',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannelId,
          'Tracker reminders',
          channelDescription: 'Usage reminders and tracker updates',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
    debugPrint('[Push] shown');
  }

  /// Routes an opened push. Reminder pushes open Usage Confirmation;
  /// everything else opens the Notifications screen.
  void _handlePushOpen(RemoteMessage message) {
    final data = message.data;
    final type = '${data['type'] ?? ''}';
    final sessionId = _dataValue(data, 'sessionId', 'session_id');
    if (type == 'reminder' && sessionId != null) {
      onOpenSession?.call(sessionId);
      return;
    }
    onOpenNotifications?.call();
  }

  /// Start the confirmation reminder for one active session.
  /// [intervalMinutes] is 40 or 60 (from reminderIntervalProvider).
  /// [trackerId] is the asset_trackers.id uuid.
  /// When the timer fires:
  ///   1. the tracker is marked Pending Confirmation,
  ///   2. a notification with "Still Using" / "Finished" is shown,
  ///   3. if the user answers "Still Using", the app must call this
  ///      method again to start the NEXT reminder (see main.dart wiring).
  /// Call [cancelReminder] when the session ends.
  void scheduleConfirmationReminder({
    required String sessionId,
    required String trackerId,
    required int intervalMinutes,
  }) {
    cancelReminder(sessionId);
    _timers[sessionId] = Timer(
      Duration(minutes: intervalMinutes),
      () async {
        // No answer yet -> tracker waits for confirmation. The session
        // itself stays ACTIVE (never auto-ended — project spec).
        await _store.markTrackerPendingConfirmation(sessionId);
        await _showReminder(sessionId: sessionId);
        _noResponseTimers[sessionId]?.cancel();
        _noResponseTimers[sessionId] = Timer(
          const Duration(minutes: 15),
          () => notifyAdminOnNoResponse(sessionId: sessionId),
        );
      },
    );
  }

  /// Creates the notification channel if it does not exist yet.
  /// Returns false when the platform has no Android implementation.
  Future<bool> _ensureChannel() async {
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    try {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _reminderChannelId,
          'Tracker reminders',
          description: 'Usage reminders and tracker updates',
          importance: Importance.high,
        ),
      );
      return true;
    } catch (error) {
      debugPrint('[Push] could not create the channel: $error');
      return false;
    }
  }

  Future<void> _showReminder({
    required String sessionId,
    String? trackerLabel,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      _reminderChannelId,
      'Tracker reminders',
      channelDescription: 'Asks whether you are still using the tracker',
      importance: Importance.high,
      priority: Priority.high,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction('still_using', 'Still Using'),
        AndroidNotificationAction('finished', 'Finished'),
      ],
    );
    const details = NotificationDetails(android: androidDetails);
    await _local.show(
      id: sessionId.hashCode,
      title: trackerLabel == null || trackerLabel.isEmpty
          ? 'Still using the tracker?'
          : 'Still using $trackerLabel?',
      body: 'Tap Still Using to keep your session, or Finished to release it.',
      notificationDetails: details,
      payload: 'session:$sessionId',
    );
  }

  void cancelReminder(String sessionId) {
    _timers.remove(sessionId)?.cancel();
    _noResponseTimers.remove(sessionId)?.cancel();
  }

  void cancelAllReminders() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    for (final timer in _noResponseTimers.values) {
      timer.cancel();
    }
    _noResponseTimers.clear();
  }

  /// The employee did not answer the reminder: write a notification
  /// row for EVERY admin so they see it in the admin Notifications
  /// screen. The server-side scheduler does the same check when the app
  /// is closed.
  Future<void> notifyAdminOnNoResponse({
    required String sessionId,
  }) async {
    await _store.notifyAdminsNoResponse(sessionId);
  }

  /// Save this device's Firebase Installation ID in
  /// `tracker_fcm_tokens` so the `send-push` / `send-due-reminders`
  /// Edge Functions can deliver messages to it.
  Future<void> saveFcmToken(String userId) async {
    if (_lastTokenSavedForUser == userId) return;
    // A new user means a new listener: cancel the old one so a refresh is
    // never saved under the previous user's id.
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onRegistered.listen((registrationId) async {
      _lastSavedToken = registrationId;
      await _store.upsertFcmToken(
        userId: userId,
        token: registrationId,
        platform:
            defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      );
    });
    await _messaging.register();
    _lastTokenSavedForUser = userId;
  }

  /// Stop receiving pushes for this device when the user signs out, and
  /// delete the stored installation ID so a sign-out on a shared phone
  /// cannot receive the previous user's notifications.
  Future<void> handleSignedOut() async {
    final userId = _lastTokenSavedForUser;
    final token = _lastSavedToken;
    _lastTokenSavedForUser = null;
    _lastSavedToken = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    cancelAllReminders();
    if (userId != null && token != null) {
      try {
        // The row delete needs the session, so keep it before sign-out. Cap
        // it so a weak network does not block the employee.
        await _store
            .removeFcmToken(userId: userId, token: token)
            .timeout(const Duration(seconds: 2));
      } catch (error) {
        debugPrint('[Push] could not remove the installation ID: $error');
      }
    }
    // Firebase deletes the token over the network. Do not wait for it.
    unawaited(_unregisterFromFcm());
  }

  Future<void> _unregisterFromFcm() async {
    try {
      await _messaging.unregister();
    } catch (error) {
      debugPrint('[Push] could not unregister from FCM: $error');
    }
  }
}

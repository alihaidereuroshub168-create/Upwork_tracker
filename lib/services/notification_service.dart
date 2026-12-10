// NotificationService — usage-confirmation reminders + FCM token saving.
//
// HOW REMINDERS WORK (read this before changing anything):
// The spec says: remind the employee every 40 or 60 minutes, ask
// "Still Using / Finished". If they answer Still Using, update the
// confirmation time. If Finished, release the tracker. If they do NOT
// answer, notify the admin — but NEVER end the session automatically.
//
// This client file does the IN-APP part with flutter_local_notifications:
// a Timer fires after [intervalMinutes] and shows a notification with two
// action buttons. The buttons call back into SupabaseService through the
// callbacks you wire up in main.dart.
//
// HONEST LIMIT: a Dart Timer only runs while the app process is alive.
// If the app is killed, the timer dies with it. Reliable reminders when
// the app is closed need SERVER-SIDE sending: an Edge Function that reads
// active sessions and sends FCM messages (see README, "What is NOT
// included"). This file saves the FCM token to `tracker_fcm_tokens` so
// that server part can find the device later. Do not pretend the Timer
// alone is a production push system.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'supabase_service.dart';

class NotificationService {
  final FlutterLocalNotificationsPlugin _local;
  final FirebaseMessaging _messaging;
  final SupabaseService _store;

  /// Called when the user taps "Still Using" on a reminder.
  /// The app wires this to SupabaseService.confirmStillUsing(sessionId).
  void Function(String sessionId)? onStillUsing;

  /// Called when the user taps "Finished" on a reminder.
  /// The app wires this to SupabaseService.releaseTracker(...).
  void Function(String sessionId)? onFinished;

  final Map<String, Timer> _timers = {};
  final Map<String, Timer> _noResponseTimers = {};

  /// Guard so the FCM token is not upserted on every profile emission.
  String? _lastTokenSavedForUser;
  StreamSubscription<String>? _tokenRefreshSub;

  NotificationService({
    FlutterLocalNotificationsPlugin? local,
    FirebaseMessaging? messaging,
    required SupabaseService store,
  })  : _local = local ?? FlutterLocalNotificationsPlugin(),
        _messaging = messaging ?? FirebaseMessaging.instance,
        _store = store;

  /// Call once at app start (in main.dart, before runApp finishes
  /// setting up). Asks for permission on Android 13+ and iOS, then
  /// registers the action-button handler.
  Future<void> init() async {
    // 'ic_launcher' is the default Flutter launcher icon (see
    // android/app/src/main/res/mipmap-*). The plugin looks it up in
    // drawable first, then mipmap.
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
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _messaging.requestPermission();
  }

  void _onNotificationResponse(NotificationResponse response) {
    // Payload format: 'session:<sessionId>' (set in _showReminder).
    final payload = response.payload ?? '';
    if (!payload.startsWith('session:')) return;
    final sessionId = payload.substring('session:'.length);
    if (response.actionId == 'still_using') {
      onStillUsing?.call(sessionId);
    } else if (response.actionId == 'finished') {
      onFinished?.call(sessionId);
    }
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
        await _showReminder(sessionId: sessionId, trackerId: trackerId);
        _noResponseTimers[sessionId]?.cancel();
        _noResponseTimers[sessionId] = Timer(
          const Duration(minutes: 15),
          () => notifyAdminOnNoResponse(sessionId: sessionId),
        );
      },
    );
  }

  Future<void> _showReminder({
    required String sessionId,
    required String trackerId,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'tracker_reminders',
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
      title: 'Still using $trackerId?',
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
  /// screen. Call this when your app decides the reminder went
  /// unanswered (for example 15 minutes after it was shown).
  Future<void> notifyAdminOnNoResponse({
    required String sessionId,
  }) async {
    await _store.notifyAdminsNoResponse(sessionId);
  }

  /// Save this device's FCM token in `tracker_fcm_tokens` so a future
  /// server (Edge Function) can send push messages to it.
  /// TODO (server): an Edge Function must read these tokens and send the
  /// reminder via FCM — the client cannot send FCM to other devices
  /// by itself. See README, "What is NOT included".
  Future<void> saveFcmToken(String userId) async {
    if (_lastTokenSavedForUser == userId) return;
    // A new user means a new listener: cancel the old one so a token
    // refresh is never saved under the previous user's id.
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onRegistered.listen((registrationId) async {
      await _store.upsertFcmToken(
        userId: userId,
        token: registrationId,
        platform: Platform.isIOS ? 'ios' : 'android',
      );
    });
    await _messaging.register();
    _lastTokenSavedForUser = userId;
  }
}

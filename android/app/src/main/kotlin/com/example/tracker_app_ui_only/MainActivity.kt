package com.example.tracker_app_ui_only

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Forwards Supabase invite / password-reset deep links to Dart.
 *
 * On Flutter 3.50 the embedder verifies entrypoint intents; external
 * intents fail verification (warning log in debug, extras ignored in
 * release) and the activity intent may be sanitized/replaced during
 * super.onCreate. On-device logs (07:04:53) showed the VIEW intent
 * arriving with the correct data URI, yet Dart received null on both
 * this channel and app_links — the original intent the subclass saw
 * in onCreate no longer carried the data by the time plugins read it.
 *
 * Fix: capture the link at EVERY lifecycle point (before and after
 * super.onCreate, in configureFlutterEngine, and in onResume) so
 * whichever intent instance still carries the data is the one we
 * forward. Dart dedupes token_hash exchanges, so re-delivery of the
 * same link is harmless.
 */
class MainActivity : FlutterActivity() {
  private var deepLinkChannel: MethodChannel? = null

  // Link waiting for Dart to claim it via getInitialLink.
  private var pendingLink: String? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    capture(intent, "onCreate(before-super)")
    super.onCreate(savedInstanceState)
    // The embedder may have replaced the intent during super.onCreate;
    // re-read whatever it holds now.
    capture(intent, "onCreate(after-super)")
  }

  override fun onNewIntent(intent: Intent) {
    setIntent(intent)
    capture(intent, "onNewIntent")
    super.onNewIntent(intent)
    notifyDart(pendingLink)
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    capture(intent, "configureFlutterEngine")
    val channel =
      MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
    deepLinkChannel = channel
    channel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
      if (call.method == "getInitialLink") {
        Log.d(TAG, "getInitialLink -> $pendingLink")
        result.success(pendingLink)
        pendingLink = null
      } else {
        result.notImplemented()
      }
    }
    // Cold start with a link: try Dart immediately; if its handler is
    // not registered yet the error callback keeps pendingLink so the
    // Dart-side getInitialLink call still receives it.
    notifyDart(pendingLink)

    // Android only shows the POST_NOTIFICATIONS dialog until the user has
    // denied it twice; afterwards the app must send them to Settings.
    val notificationsChannel =
      MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATIONS_CHANNEL)
    notificationsChannel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
      if (call.method == "openNotificationSettings") {
        try {
          val intent =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
              Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(
                Settings.EXTRA_APP_PACKAGE,
                packageName
              )
            } else {
              Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName")
              )
            }
          startActivity(intent)
          result.success(true)
        } catch (error: Exception) {
          Log.w(TAG, "could not open notification settings: ${error.message}")
          result.error("settings", error.message, null)
        }
      } else {
        result.notImplemented()
      }
    }
  }

  override fun onResume() {
    super.onResume()
    // Last chance: by resume time the embedder has finished any
    // intent sanitization, and a still-unclaimed link can be pushed
    // to Dart now that its handler is registered.
    if (capture(intent, "onResume")) {
      notifyDart(pendingLink)
    }
  }

  /** Extract and stash the link if this intent carries one. */
  private fun capture(intent: Intent?, source: String): Boolean {
    val link = extractLink(intent)
    Log.d(
      TAG,
      "capture[$source] action=${intent?.action} " +
        "dataString=${intent?.dataString} data=${intent?.data} -> $link"
    )
    if (link != null) {
      pendingLink = link
      return true
    }
    return false
  }

  private fun notifyDart(link: String?) {
    if (link == null) return
    try {
      deepLinkChannel?.invokeMethod(
        "onDeepLink",
        link,
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            pendingLink = null
          }

          override fun error(
            errorCode: String,
            errorMessage: String?,
            errorDetails: Any?
          ) {
            // No Dart handler yet; pendingLink stays for getInitialLink.
          }

          override fun notImplemented() {}
        }
      )
    } catch (_: Exception) {
      // Channel not ready yet; pendingLink stays for getInitialLink.
    }
  }

  private fun extractLink(intent: Intent?): String? {
    if (intent == null) return null
    val data = intent.dataString ?: intent.data?.toString() ?: return null
    if (!data.startsWith("com.example.tracker_app_ui_only:")) return null
    return data
  }

  companion object {
    private const val CHANNEL = "com.example.tracker_app_ui_only/deep_link"
    private const val NOTIFICATIONS_CHANNEL =
      "com.example.tracker_app_ui_only/notifications"
    private const val TAG = "TrackerDeepLink"
  }
}

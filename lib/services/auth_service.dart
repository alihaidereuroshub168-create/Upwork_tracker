// AuthService — Supabase Auth + the `tracker_users` profile row.
//
// Passwords are NEVER stored in the app or in the database: Supabase Auth
// hashes them on its own servers. The `tracker_users` row only holds
// profile data (name, email, role, department, is_active, phone).
//
// Employee accounts are created by the admin-protected create-employee
// Edge Function, without exposing service credentials in the client.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_user.dart';

class AuthService {
  final SupabaseClient _client;

  AuthService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  GoTrueClient get _auth => _client.auth;

  /// Raw Supabase user stream (null when signed out).
  Stream<User?> get authStateChanges {
    return _auth.onAuthStateChange.map((state) => state.session?.user);
  }

  User? get currentUser => _auth.currentUser;

  /// The signed-in user's AppUser profile, kept up to date in real time.
  /// Emits null when signed out or when no `tracker_users` row exists yet.
  Stream<AppUser?> get currentAppUser {
    return _auth.onAuthStateChange.asyncMap((state) async {
      final user = state.session?.user;
      if (user == null) return null;
      return fetchProfile(user.id);
    });
  }

  /// One-time fetch of a profile by Auth uid (null when no row exists).
  Future<AppUser?> fetchProfile(String authUserId) async {
    final row = await _client
        .from('tracker_users')
        .select()
        .eq('auth_user_id', authUserId)
        .maybeSingle();
    if (row == null) return null;
    return AppUser.fromJson(row);
  }

  /// One-time fetch of the signed-in user's profile (null if not signed in).
  Future<AppUser?> fetchCurrentAppUser() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    return fetchProfile(user.id);
  }

  /// Sign in with email + password. Throws AuthException with messages
  /// like 'Invalid login credentials'.
  /// Deactivated employees (is_active == false) are signed straight back
  /// out — an admin must re-activate the account first.
  Future<AppUser> signIn(String email, String password) async {
    final response = await _auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final user = response.user;
    if (user == null) {
      throw const AuthException('Sign-in failed. Please try again.');
    }
    final appUser = await fetchProfile(user.id);
    if (appUser == null) {
      await _auth.signOut();
      throw const AuthException(
        'No user profile found for this account. Ask the admin.',
      );
    }
    if (!appUser.isActive) {
      await _auth.signOut();
      throw const AuthException(
        'This account has been deactivated. Ask the admin.',
      );
    }
    return appUser;
  }

  /// Runs before the session is removed, while the client still has the
  /// user's access token. main.dart uses it to delete this device's push
  /// token; the delete needs the signed-in role, so it must run first.
  Future<void> Function()? beforeSignOut;

  Future<void> signOut() async {
    // Push cleanup needs the session, so it runs first. Cap it: a slow
    // network must not keep the employee waiting on the screen.
    try {
      await beforeSignOut?.call().timeout(const Duration(seconds: 2));
    } catch (error) {
      debugPrint('[SignOut] push cleanup skipped: $error');
    }

    // The local session is removed at once. The revoke call to the server is
    // not awaited, so a weak connection cannot hold the sign-out.
    unawaited(
      _auth
          .signOut()
          .timeout(const Duration(seconds: 3))
          .catchError((Object error) {
        debugPrint('[SignOut] session revoke skipped: $error');
      }),
    );
  }

  Future<void> resetPasswordForEmail(String email) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty) {
      throw const AuthException('Enter your email address first.');
    }
    await _auth.resetPasswordForEmail(
      normalizedEmail,
      redirectTo:
          'https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect',
    );
  }

  /// Sets the password for the currently signed-in user — used by the
  /// Set Password screen after an invitation or recovery link has
  /// exchanged its tokens for a session. Also clears the
  /// `needs_password_setup` user-metadata flag set at invite time, so
  /// the app stops routing this user to the Set Password screen.
  Future<void> updatePassword(String password) async {
    await _auth.updateUser(UserAttributes(
      password: password,
      data: <String, dynamic>{'needs_password_setup': false},
    ));
  }

  /// Invites an employee through the admin-only Edge Function. The function
  /// creates the Auth user, sends the verification email, and inserts their
  /// tracker_users profile without exposing the service-role key to the app.
  Future<void> inviteEmployee({
    required String name,
    required String email,
    required String department,
    String? phone,
  }) async {
    await _client.functions.invoke(
      'create-employee',
      body: <String, dynamic>{
        'name': name.trim(),
        'email': email.trim(),
        'department': department.trim(),
        'phone': phone?.trim(),
      },
    );
  }

  /// Re-sends the "set your password" email to an employee who already has
  /// an account — for an invite link that expired or was already tapped.
  /// create-employee cannot do this (Supabase refuses an email that is
  /// already registered), so this goes through the resend-invite function.
  Future<void> resendInvite(String email) async {
    await _client.functions.invoke(
      'resend-invite',
      body: <String, dynamic>{'email': email.trim()},
    );
  }

  /// Deactivate an employee while preserving their profile and history.
  Future<void> deactivateEmployee(String employeeId) async {
    await _client.rpc(
      'tracker_set_employee_active',
      params: <String, dynamic>{
        'p_employee_id': employeeId,
        'p_is_active': false,
      },
    );
  }

  /// Re-activate a deactivated employee.
  Future<void> activateEmployee(String employeeId) async {
    await _client.rpc(
      'tracker_set_employee_active',
      params: <String, dynamic>{
        'p_employee_id': employeeId,
        'p_is_active': true,
      },
    );
  }

  /// Remove an employee account when no tracker history needs preservation.
  Future<void> removeEmployee(String employeeId) async {
    await _client.functions.invoke(
      'remove-employee',
      body: <String, dynamic>{'employeeId': employeeId},
    );
  }
}

import 'package:supabase_flutter/supabase_flutter.dart';
import 'user_profile_service.dart';

/// AuthService
/// ───────────
/// Thin, clean wrapper around Supabase Auth.
///
/// Usage:
///   final auth = AuthService();
///   await auth.registerUser(email, password);
///   await auth.loginUser(email, password);
///   await auth.logoutUser();
///   bool ok = auth.isLoggedIn;
///   User? user = auth.currentUser;
///
/// Throws [AuthException] on failure — catch in the UI layer.

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  // ── State ─────────────────────────────────────────────────────
  bool get isLoggedIn => _client.auth.currentSession != null;
  User? get currentUser => _client.auth.currentUser;
  String? get currentUserId => _client.auth.currentUser?.id;
  String? get currentUserEmail => _client.auth.currentUser?.email;

  /// Stream of auth state changes — use in SplashScreen / root router.
  Stream<AuthState> get onAuthStateChange =>
      _client.auth.onAuthStateChange;

  // ── Register ──────────────────────────────────────────────────
  /// Creates a new Supabase Auth user.
  /// Returns the created [User].
  /// Throws [AuthException] if email already in use or validation fails.
  Future<User> registerUser({
    required String email,
    required String password,
  }) async {
    _validateFields(email: email, password: password);

    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
    );

    if (response.user == null) {
      throw const AuthException(
        'Registration failed. Please try again.',
        statusCode: '500',
      );
    }
    await UserProfileService().clearAll();
    return response.user!;
  }

  // ── Login ─────────────────────────────────────────────────────
  /// Signs in with email + password.
  /// Returns the authenticated [User].
  Future<User> loginUser({
    required String email,
    required String password,
  }) async {
    _validateFields(email: email, password: password);

    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );

    if (response.user == null) {
      throw const AuthException(
        'Invalid email or password.',
        statusCode: '400',
      );
    }
    await UserProfileService().clearAll();
    return response.user!;
  }

  // ── Logout ────────────────────────────────────────────────────
  Future<void> logoutUser() async {
    await UserProfileService().clearAll();
    await _client.auth.signOut();
  }

  // ── Password Reset ────────────────────────────────────────────
  Future<void> sendPasswordReset(String email) async {
    if (email.trim().isEmpty) {
      throw const AuthException(
        'Please enter your email address.',
        statusCode: '400',
      );
    }
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  // ── Helpers ───────────────────────────────────────────────────
  void _validateFields({required String email, required String password}) {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const AuthException(
        'Email and password cannot be empty.',
        statusCode: '400',
      );
    }
    if (password.length < 6) {
      throw const AuthException(
        'Password must be at least 6 characters.',
        statusCode: '400',
      );
    }
  }
}

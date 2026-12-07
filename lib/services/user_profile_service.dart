import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_profile_model.dart';
import 'auth_service.dart';

/// UserProfileService
/// ──────────────────
/// Manages reading and writing of the user health profile in Supabase,
/// with an offline/guest JSON mirror in SharedPreferences (`'local_profile'`).
///
/// Table schema (run in Supabase SQL Editor):
/// ─────────────────────────────────────────
/// create table public.profiles (
///   id uuid references auth.users on delete cascade primary key,
///   name text,
///   age int,
///   gender text,
///   weight_kg float,
///   height_cm float,
///   bmi float,
///   diet_type text default 'Standard',
///   health_conditions jsonb default '[]',
///   allergies jsonb default '[]',
///   goal text default 'Maintain health',
///   strictness int default 50,
///   created_at timestamptz default now()
/// );
/// alter table public.profiles enable row level security;
/// create policy "Users can view own profile"
///   on profiles for select using (auth.uid() = id);
/// create policy "Users can insert own profile"
///   on profiles for insert with check (auth.uid() = id);
/// create policy "Users can update own profile"
///   on profiles for update using (auth.uid() = id);

class UserProfileService {
  static final UserProfileService _instance = UserProfileService._internal();
  factory UserProfileService() => _instance;
  UserProfileService._internal();

  static const String localProfileKey = 'local_profile';
  static const String onboardingDraftKey = 'onboarding_draft';
  static const Duration _supabaseTimeout = Duration(seconds: 4);

  SupabaseClient get _client => Supabase.instance.client;
  AuthService get _auth => AuthService();

  // In-memory cache to avoid redundant network calls within a session
  UserProfileModel? _cachedProfile;
  String? _cachedProfileUid;
  String? _observedUid;

  /// Optional guest profile captured before sign-in; only transferred to
  /// Supabase if the user explicitly confirms after authentication.
  UserProfileModel? pendingGuestTransfer;

  // Testability hooks (only overridden in tests)
  String? Function()? _uidOverride;
  String? Function()? _emailOverride;
  Future<Map<String, dynamic>?> Function(String uid)? _remoteFetchOverride;
  Future<void> Function(Map<String, dynamic> data)? _remoteUpsertOverride;
  Future<void> Function(String uid, Map<String, dynamic> patch)?
      _remoteUpdateOverride;
  Duration? _timeoutOverride;

  @visibleForTesting
  void configureForTesting({
    String? Function()? uidProvider,
    String? Function()? emailProvider,
    Future<Map<String, dynamic>?> Function(String uid)? remoteFetch,
    Future<void> Function(Map<String, dynamic> data)? remoteUpsert,
    Future<void> Function(String uid, Map<String, dynamic> patch)? remoteUpdate,
    Duration? timeout,
  }) {
    _uidOverride = uidProvider;
    _emailOverride = emailProvider;
    _remoteFetchOverride = remoteFetch;
    _remoteUpsertOverride = remoteUpsert;
    _remoteUpdateOverride = remoteUpdate;
    _timeoutOverride = timeout;
    _cachedProfile = null;
    _cachedProfileUid = null;
    _observedUid = null;
  }

  @visibleForTesting
  void resetForTesting() {
    _uidOverride = null;
    _emailOverride = null;
    _remoteFetchOverride = null;
    _remoteUpsertOverride = null;
    _remoteUpdateOverride = null;
    _timeoutOverride = null;
    _cachedProfile = null;
    _cachedProfileUid = null;
    _observedUid = null;
  }

  bool get isAuthenticated => _currentUserId != null;

  String? get _currentUserId =>
      _uidOverride != null ? _uidOverride!() : _auth.currentUserId;

  String? get _currentUserEmail =>
      _emailOverride != null ? _emailOverride!() : _auth.currentUserEmail;

  Duration get _timeout => _timeoutOverride ?? _supabaseTimeout;

  // ── Unified Non-Throwing Resolver ─────────────────────────────
  /// Resolves the active user profile without ever throwing or returning null.
  /// Order:
  ///   1. In-memory cache
  ///   2. Supabase (if logged in, with short timeout) -> mirrored to 'local_profile'
  ///   3. Local profile in SharedPreferences ('local_profile')
  ///   4. Empty UserProfileModel()
  Future<UserProfileModel> current() async {
    final uid = _currentUserId;
    _syncIdentity(uid);
    if (_cachedProfile != null && _cachedProfileUid == uid) {
      return _cachedProfile!;
    }
    if (uid != null) {
      try {
        final remote = await _fetchFromSupabase(uid);
        if (remote != null) {
          _setCached(remote, uid);
          await _writeLocalProfile(remote);
          return remote;
        }
      } catch (_) {
        // Offline, timeout, or transient backend error — fall through to local copy.
      }
    }

    if (uid != null) return UserProfileModel(id: uid, email: _currentUserEmail ?? '');
    // Guest sessions never inherit the last authenticated user's local mirror.
    return UserProfileModel();
  }

  // ── Save / Upsert ─────────────────────────────────────────────
  /// Saves the user's health profile.
  /// Logged-in users upsert to Supabase and mirror to `'local_profile'`.
  /// Guest users save only to in-memory cache and `'local_profile'`.
  Future<void> saveProfile(UserProfileModel profile) async {
    final uid = _currentUserId;
    _syncIdentity(uid);
    if (uid == null) {
      _setCached(profile.copyWith(bmi: profile.computedBmi,
        updatedAt: DateTime.now().toUtc()), null);
      return;
    }

    final saved = profile.copyWith(
      id: uid,
      email: _currentUserEmail ?? profile.email,
      bmi: profile.computedBmi,
      updatedAt: DateTime.now().toUtc(),
    );
    final data = saved.toSupabaseJson();

    if (_remoteUpsertOverride != null) {
      await _remoteUpsertOverride!(data).timeout(_timeout);
    } else {
      await _client.from('profiles').upsert(data).timeout(_timeout);
    }

    _setCached(saved, uid);
    await _writeLocalProfile(saved);
  }

  /// Partially updates an existing authenticated user's profile without
  /// resetting onboarding or overwriting unrelated sections.
  ///
  /// Throws [StateError] if called by an unauthenticated guest user.
  /// Sends ONLY the changed columns to Supabase when a row already exists.
  Future<UserProfileModel> patchProfile(
    UserProfileModel Function(UserProfileModel current) updater,
  ) async {
    final uid = _currentUserId;
    if (uid == null) {
      throw StateError('Sign in required to save profile changes.');
    }

    final existing = await _fetchFromSupabase(uid) ??
        _cachedProfile ??
        await _readLocalProfile();
    final base = existing ?? UserProfileModel(id: uid);

    var updated = updater(base);
    updated = updated.copyWith(
      id: uid,
      email: _currentUserEmail ?? updated.email,
      bmi: updated.computedBmi,
      onboardingCompleted:
          updated.onboardingCompleted || base.effectiveOnboardingCompleted,
      updatedAt: DateTime.now().toUtc(),
    );

    if (existing != null) {
      final patch = updated.diffSupabaseFields(base);
      if (_remoteUpdateOverride != null) {
        await _remoteUpdateOverride!(uid, patch).timeout(_timeout);
      } else if (_remoteUpsertOverride != null) {
        await _remoteUpsertOverride!(updated.toSupabaseJson()).timeout(_timeout);
      } else {
        await _client
            .from('profiles')
            .update(patch)
            .eq('id', uid)
            .timeout(_timeout);
      }
    } else {
      final data = updated.toSupabaseJson();
      if (_remoteUpsertOverride != null) {
        await _remoteUpsertOverride!(data).timeout(_timeout);
      } else {
        await _client.from('profiles').upsert(data).timeout(_timeout);
      }
    }

    _cachedProfile = updated;
    _cachedProfileUid = uid;
    await _writeLocalProfile(updated);
    return updated;
  }

  /// Reads any locally stored guest profile without consulting Supabase.
  Future<UserProfileModel?> readLocalGuestProfile() => _readLocalProfile();

  // ── Onboarding Draft (Save & Resume) ──────────────────────────
  Future<void> saveDraft(UserProfileModel draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(onboardingDraftKey, jsonEncode(draft.toJson()));
    } catch (_) {
      // Never throw on draft save.
    }
  }

  Future<UserProfileModel?> loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(onboardingDraftKey);
      if (raw == null || raw.trim().isEmpty) return null;
      return UserProfileModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(onboardingDraftKey);
    } catch (_) {
      // Never throw on draft cleanup.
    }
  }

  // ── Fetch ─────────────────────────────────────────────────────
  /// Fetches the profile for the currently logged-in user (or local profile
  /// for guests / offline fallback). Returns null if no profile exists yet.
  Future<UserProfileModel?> getProfile({bool forceRefresh = false}) async {
    final uid = _currentUserId;
    _syncIdentity(uid);
    if (!forceRefresh && _cachedProfile != null && _cachedProfileUid == uid) {
      return _cachedProfile;
    }
    if (uid == null) {
      return null;
    }

    try {
      final remote = await _fetchFromSupabase(uid);
      if (remote != null) {
        _setCached(remote, uid);
        await _writeLocalProfile(remote);
        return remote;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── Profile Exists Check ──────────────────────────────────────
  /// Returns true if the active user has a profile in Supabase or locally.
  Future<bool> hasProfile() async {
    final profile = await getProfile();
    return profile != null;
  }

  /// Returns true if the user has completed onboarding (or has a legacy
  /// profile with body stats).
  Future<bool> isOnboardingCompleted() async {
    final profile = await getProfile();
    return profile != null && profile.effectiveOnboardingCompleted;
  }

  // ── Cache / Local Cleanup ─────────────────────────────────────
  void clearCache() { _cachedProfile = null; _cachedProfileUid = null; }

  void _syncIdentity(String? uid) {
    if (_observedUid == uid) return;
    clearCache();
    _observedUid = uid;
  }

  void _setCached(UserProfileModel profile, String? uid) {
    _cachedProfile = profile;
    _cachedProfileUid = uid;
  }

  /// Clears both the in-memory cache and the `'local_profile'` entry in
  /// SharedPreferences so another user's profile never leaks across accounts.
  Future<void> clearAll() async {
    clearCache();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(localProfileKey);
      await prefs.remove(onboardingDraftKey);
    } catch (_) {
      // Never throw during cleanup.
    }
  }

  // ── Internal Storage Helpers ──────────────────────────────────
  Future<UserProfileModel?> _fetchFromSupabase(String uid) async {
    final Map<String, dynamic>? data;
    if (_remoteFetchOverride != null) {
      data = await _remoteFetchOverride!(uid).timeout(_timeout);
    } else {
      data = await _client
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle()
          .timeout(_timeout);
    }
    if (data == null) return null;

    final email = _currentUserEmail ?? '';
    return UserProfileModel.fromSupabaseJson(data).copyWith(email: email);
  }

  Future<void> _writeLocalProfile(UserProfileModel profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(localProfileKey, jsonEncode(profile.toJson()));
    } catch (_) {
      // Keep profile resolution resilient even if SharedPreferences fails.
    }
  }

  Future<UserProfileModel?> _readLocalProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(localProfileKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return UserProfileModel.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  // ── BMI Utils (static, no auth required) ──────────────────────
  static double calculateBMI(double weightKg, double heightCm) =>
      UserProfileModel.calculateBMI(weightKg, heightCm);

  static String getBMILabel(double bmi) =>
      UserProfileModel.getBMILabel(bmi);
}

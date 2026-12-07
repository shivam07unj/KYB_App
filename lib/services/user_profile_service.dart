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
  static const Duration _supabaseTimeout = Duration(seconds: 4);

  SupabaseClient get _client => Supabase.instance.client;
  AuthService get _auth => AuthService();

  // In-memory cache to avoid redundant network calls within a session
  UserProfileModel? _cachedProfile;

  // Testability hooks (only overridden in tests)
  String? Function()? _uidOverride;
  String? Function()? _emailOverride;
  Future<Map<String, dynamic>?> Function(String uid)? _remoteFetchOverride;
  Future<void> Function(Map<String, dynamic> data)? _remoteUpsertOverride;
  Duration? _timeoutOverride;

  @visibleForTesting
  void configureForTesting({
    String? Function()? uidProvider,
    String? Function()? emailProvider,
    Future<Map<String, dynamic>?> Function(String uid)? remoteFetch,
    Future<void> Function(Map<String, dynamic> data)? remoteUpsert,
    Duration? timeout,
  }) {
    _uidOverride = uidProvider;
    _emailOverride = emailProvider;
    _remoteFetchOverride = remoteFetch;
    _remoteUpsertOverride = remoteUpsert;
    _timeoutOverride = timeout;
    _cachedProfile = null;
  }

  @visibleForTesting
  void resetForTesting() {
    _uidOverride = null;
    _emailOverride = null;
    _remoteFetchOverride = null;
    _remoteUpsertOverride = null;
    _timeoutOverride = null;
    _cachedProfile = null;
  }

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
    if (_cachedProfile != null) {
      return _cachedProfile!;
    }

    final uid = _currentUserId;
    if (uid != null) {
      try {
        final remote = await _fetchFromSupabase(uid);
        if (remote != null) {
          _cachedProfile = remote;
          await _writeLocalProfile(remote);
          return remote;
        }
      } catch (_) {
        // Offline, timeout, or transient backend error — fall through to local copy.
      }
    }

    final local = await _readLocalProfile();
    if (local != null) {
      _cachedProfile = local;
      return local;
    }

    return UserProfileModel();
  }

  // ── Save / Upsert ─────────────────────────────────────────────
  /// Saves the user's health profile.
  /// Logged-in users upsert to Supabase and mirror to `'local_profile'`.
  /// Guest users save only to in-memory cache and `'local_profile'`.
  Future<void> saveProfile(UserProfileModel profile) async {
    final uid = _currentUserId;
    if (uid == null) {
      _cachedProfile = profile;
      await _writeLocalProfile(profile);
      return;
    }

    final saved = profile.copyWith(
      id: uid,
      email: _currentUserEmail ?? profile.email,
    );
    final data = saved.toSupabaseJson();

    if (_remoteUpsertOverride != null) {
      await _remoteUpsertOverride!(data).timeout(_timeout);
    } else {
      await _client.from('profiles').upsert(data).timeout(_timeout);
    }

    _cachedProfile = saved;
    await _writeLocalProfile(saved);
  }

  // ── Fetch ─────────────────────────────────────────────────────
  /// Fetches the profile for the currently logged-in user (or local profile
  /// for guests / offline fallback). Returns null if no profile exists yet.
  Future<UserProfileModel?> getProfile({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedProfile != null) {
      return _cachedProfile;
    }

    final uid = _currentUserId;
    if (uid == null) {
      final local = await _readLocalProfile();
      if (local != null) _cachedProfile = local;
      return local;
    }

    try {
      final remote = await _fetchFromSupabase(uid);
      if (remote != null) {
        _cachedProfile = remote;
        await _writeLocalProfile(remote);
        return remote;
      }
      return null;
    } catch (_) {
      final local = await _readLocalProfile();
      if (local != null) _cachedProfile = local;
      return local;
    }
  }

  // ── Profile Exists Check ──────────────────────────────────────
  /// Returns true if the active user has a profile in Supabase or locally.
  Future<bool> hasProfile() async {
    final profile = await getProfile();
    return profile != null;
  }

  // ── Cache / Local Cleanup ─────────────────────────────────────
  void clearCache() => _cachedProfile = null;

  /// Clears both the in-memory cache and the `'local_profile'` entry in
  /// SharedPreferences so another user's profile never leaks across accounts.
  Future<void> clearAll() async {
    _cachedProfile = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(localProfileKey);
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

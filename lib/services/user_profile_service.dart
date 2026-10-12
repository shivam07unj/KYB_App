import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_profile_model.dart';
import 'auth_service.dart';

/// UserProfileService
/// ──────────────────
/// Manages reading and writing of the user health profile in Supabase.
/// Operates on the `profiles` table (tied to auth.users via UUID PK).
///
/// All methods require the user to be authenticated.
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

  SupabaseClient get _client => Supabase.instance.client;
  AuthService get _auth => AuthService();

  // In-memory cache to avoid redundant network calls within a session
  UserProfileModel? _cachedProfile;

  // ── Save / Upsert ─────────────────────────────────────────────
  /// Inserts or updates the user's health profile.
  /// Must be called after successful registration + onboarding.
  Future<void> saveProfile(UserProfileModel profile) async {
    final uid = _auth.currentUserId;
    if (uid == null) throw Exception('Not authenticated');

    final data = profile.copyWith(id: uid).toSupabaseJson();

    await _client.from('profiles').upsert(data);
    _cachedProfile = profile.copyWith(id: uid);
  }

  // ── Fetch ─────────────────────────────────────────────────────
  /// Fetches the profile for the currently logged-in user.
  /// Returns null if no profile exists yet (new user, pre-onboarding).
  Future<UserProfileModel?> getProfile({bool forceRefresh = false}) async {
    final uid = _auth.currentUserId;
    if (uid == null) return null;

    // Return cached copy if available
    if (!forceRefresh && _cachedProfile != null) {
      return _cachedProfile;
    }

    final data = await _client
        .from('profiles')
        .select()
        .eq('id', uid)
        .maybeSingle();

    if (data == null) return null;

    final email = _auth.currentUserEmail ?? '';
    _cachedProfile =
        UserProfileModel.fromSupabaseJson(data).copyWith(email: email);
    return _cachedProfile;
  }

  // ── Profile Exists Check ──────────────────────────────────────
  /// Returns true if the user has completed onboarding at least once.
  Future<bool> hasProfile() async {
    final profile = await getProfile();
    return profile != null;
  }

  // ── Clear Cache ───────────────────────────────────────────────
  void clearCache() => _cachedProfile = null;

  // ── BMI Utils (static, no auth required) ──────────────────────
  static double calculateBMI(double weightKg, double heightCm) =>
      UserProfileModel.calculateBMI(weightKg, heightCm);

  static String getBMILabel(double bmi) =>
      UserProfileModel.getBMILabel(bmi);
}

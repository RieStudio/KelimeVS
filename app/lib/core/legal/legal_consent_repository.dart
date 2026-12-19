import 'package:shared_preferences/shared_preferences.dart';

import 'legal_consent_state.dart';

/// Yasal onay ve reklam tercihinin kalıcı depolama soyutlaması.
abstract interface class LegalConsentRepository {
  Future<LegalConsentState> load();

  Future<void> saveLegalAcceptance({
    required int version,
    required String acceptedAtUtcIso,
    required bool ageConfirmed13Plus,
  });

  Future<void> saveAdPreference({
    required AdPersonalizationPreference preference,
    required String updatedAtUtcIso,
  });

  Future<void> clear();
}

/// `SharedPreferences` tabanlı kalıcı yasal onay deposu.
class SharedPreferencesLegalConsentRepository
    implements LegalConsentRepository {
  static const String keyAcceptedVersion = 'legal_accepted_version';
  static const String keyAcceptedAtUtc = 'legal_accepted_at_utc';
  static const String keyAgeConfirmed13Plus = 'legal_age_confirmed_13_plus';
  static const String keyAdPreference = 'legal_ad_preference';
  static const String keyAdPreferenceUpdatedAtUtc =
      'legal_ad_preference_updated_at_utc';

  const SharedPreferencesLegalConsentRepository();

  @override
  Future<LegalConsentState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final version = prefs.getInt(keyAcceptedVersion) ?? 0;
    final acceptedAt = prefs.getString(keyAcceptedAtUtc);
    final ageConfirmed = prefs.getBool(keyAgeConfirmed13Plus) ?? false;
    final adPref = AdPersonalizationPreference.fromStorageValue(
      prefs.getString(keyAdPreference),
    );
    final adPrefUpdatedAt = prefs.getString(keyAdPreferenceUpdatedAtUtc);

    return LegalConsentState(
      isLoaded: true,
      acceptedVersion: version,
      acceptedAtUtcIso: acceptedAt,
      ageConfirmed13Plus: ageConfirmed,
      adPreference: adPref,
      adPreferenceUpdatedAtUtcIso: adPrefUpdatedAt,
    );
  }

  @override
  Future<void> saveLegalAcceptance({
    required int version,
    required String acceptedAtUtcIso,
    required bool ageConfirmed13Plus,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyAcceptedVersion, version);
    await prefs.setString(keyAcceptedAtUtc, acceptedAtUtcIso);
    await prefs.setBool(keyAgeConfirmed13Plus, ageConfirmed13Plus);
  }

  @override
  Future<void> saveAdPreference({
    required AdPersonalizationPreference preference,
    required String updatedAtUtcIso,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyAdPreference, preference.toStorageValue());
    await prefs.setString(keyAdPreferenceUpdatedAtUtc, updatedAtUtcIso);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyAcceptedVersion);
    await prefs.remove(keyAcceptedAtUtc);
    await prefs.remove(keyAgeConfirmed13Plus);
    await prefs.remove(keyAdPreference);
    await prefs.remove(keyAdPreferenceUpdatedAtUtc);
  }
}

/// Testler için bellek içi sahte [LegalConsentRepository].
class FakeLegalConsentRepository implements LegalConsentRepository {
  LegalConsentState _stored;
  int clearCallCount = 0;

  FakeLegalConsentRepository({LegalConsentState? initialState})
      : _stored = (initialState ?? const LegalConsentState()).copyWith(
          isLoaded: true,
        );

  LegalConsentState get stored => _stored;

  @override
  Future<LegalConsentState> load() async => _stored.copyWith(isLoaded: true);

  @override
  Future<void> saveLegalAcceptance({
    required int version,
    required String acceptedAtUtcIso,
    required bool ageConfirmed13Plus,
  }) async {
    _stored = _stored.copyWith(
      isLoaded: true,
      acceptedVersion: version,
      acceptedAtUtcIso: acceptedAtUtcIso,
      ageConfirmed13Plus: ageConfirmed13Plus,
    );
  }

  @override
  Future<void> saveAdPreference({
    required AdPersonalizationPreference preference,
    required String updatedAtUtcIso,
  }) async {
    _stored = _stored.copyWith(
      isLoaded: true,
      adPreference: preference,
      adPreferenceUpdatedAtUtcIso: updatedAtUtcIso,
    );
  }

  @override
  Future<void> clear() async {
    clearCallCount++;
    _stored = const LegalConsentState(isLoaded: true);
  }
}

import 'package:flutter/foundation.dart';

import '../config/legal_documents.dart';

/// Kullanıcının reklam kişiselleştirme tercihi.
enum AdPersonalizationPreference {
  /// Henüz kullanıcıya sorulmadı.
  unset,

  /// Kişiselleştirilmiş reklamlara izin verildi.
  personalized,

  /// Kişiselleştirilmemiş reklamlarla (npa=1) devam seçildi.
  nonPersonalized;

  String toStorageValue() => switch (this) {
        AdPersonalizationPreference.unset => 'unset',
        AdPersonalizationPreference.personalized => 'personalized',
        AdPersonalizationPreference.nonPersonalized => 'non_personalized',
      };

  static AdPersonalizationPreference fromStorageValue(String? raw) =>
      switch (raw) {
        'personalized' => AdPersonalizationPreference.personalized,
        'non_personalized' => AdPersonalizationPreference.nonPersonalized,
        _ => AdPersonalizationPreference.unset,
      };
}

/// Yasal onay ve reklam kişiselleştirme tercih durumu.
@immutable
class LegalConsentState {
  final bool isLoaded;
  final int acceptedVersion;
  final String? acceptedAtUtcIso;
  final bool ageConfirmed13Plus;
  final AdPersonalizationPreference adPreference;
  final String? adPreferenceUpdatedAtUtcIso;

  const LegalConsentState({
    this.isLoaded = false,
    this.acceptedVersion = 0,
    this.acceptedAtUtcIso,
    this.ageConfirmed13Plus = false,
    this.adPreference = AdPersonalizationPreference.unset,
    this.adPreferenceUpdatedAtUtcIso,
  });

  /// Testlerde onaylanmış başlangıç durumu oluşturmak için yardımcı kurucu.
  factory LegalConsentState.accepted({
    int version = LegalDocuments.legalDocsVersion,
    String acceptedAtUtcIso = '2026-01-01T00:00:00.000Z',
    AdPersonalizationPreference adPreference =
        AdPersonalizationPreference.nonPersonalized,
    String? adPreferenceUpdatedAtUtcIso = '2026-01-01T00:00:00.000Z',
  }) {
    return LegalConsentState(
      isLoaded: true,
      acceptedVersion: version,
      acceptedAtUtcIso: acceptedAtUtcIso,
      ageConfirmed13Plus: true,
      adPreference: adPreference,
      adPreferenceUpdatedAtUtcIso:
          adPreference == AdPersonalizationPreference.unset
              ? null
              : adPreferenceUpdatedAtUtcIso,
    );
  }

  /// Güncel belge sürümü kabul edilmiş ve 13+ yaş beyanı verilmiş mi?
  bool get isLegalAccepted =>
      acceptedVersion >= LegalDocuments.legalDocsVersion && ageConfirmed13Plus;

  /// İlk açılış yasal onay ekranı gösterilmeli mi?
  bool get needsLegalConsent => isLoaded && !isLegalAccepted;

  /// Reklam tercihi kullanıcı tarafından seçilmiş mi?
  bool get isAdPreferenceSelected =>
      adPreference != AdPersonalizationPreference.unset;

  /// Reklam tercih ekranı gösterilmeli mi?
  bool get needsAdConsent =>
      isLoaded && isLegalAccepted && !isAdPreferenceSelected;

  /// Reklam isteklerinde npa=1 gönderilmeli mi?
  bool get isNonPersonalizedAds =>
      adPreference == AdPersonalizationPreference.nonPersonalized;

  LegalConsentState copyWith({
    bool? isLoaded,
    int? acceptedVersion,
    String? acceptedAtUtcIso,
    bool clearAcceptedAt = false,
    bool? ageConfirmed13Plus,
    AdPersonalizationPreference? adPreference,
    String? adPreferenceUpdatedAtUtcIso,
    bool clearAdPreferenceUpdatedAt = false,
  }) {
    return LegalConsentState(
      isLoaded: isLoaded ?? this.isLoaded,
      acceptedVersion: acceptedVersion ?? this.acceptedVersion,
      acceptedAtUtcIso: clearAcceptedAt
          ? null
          : (acceptedAtUtcIso ?? this.acceptedAtUtcIso),
      ageConfirmed13Plus: ageConfirmed13Plus ?? this.ageConfirmed13Plus,
      adPreference: adPreference ?? this.adPreference,
      adPreferenceUpdatedAtUtcIso: clearAdPreferenceUpdatedAt
          ? null
          : (adPreferenceUpdatedAtUtcIso ?? this.adPreferenceUpdatedAtUtcIso),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LegalConsentState &&
          runtimeType == other.runtimeType &&
          isLoaded == other.isLoaded &&
          acceptedVersion == other.acceptedVersion &&
          acceptedAtUtcIso == other.acceptedAtUtcIso &&
          ageConfirmed13Plus == other.ageConfirmed13Plus &&
          adPreference == other.adPreference &&
          adPreferenceUpdatedAtUtcIso == other.adPreferenceUpdatedAtUtcIso;

  @override
  int get hashCode => Object.hash(
        isLoaded,
        acceptedVersion,
        acceptedAtUtcIso,
        ageConfirmed13Plus,
        adPreference,
        adPreferenceUpdatedAtUtcIso,
      );
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/legal_documents.dart';
import 'legal_consent_repository.dart';
import 'legal_consent_state.dart';

final legalConsentRepositoryProvider = Provider<LegalConsentRepository>((ref) {
  return const SharedPreferencesLegalConsentRepository();
});

/// Yasal onay ve reklam kişiselleştirme tercihini yöneten Riverpod Notifier.
class LegalConsentNotifier extends Notifier<LegalConsentState> {
  final DateTime Function() _nowUtc;
  final LegalConsentState? initialStateOverride;

  LegalConsentNotifier({
    DateTime Function()? nowUtc,
    this.initialStateOverride,
  }) : _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  @override
  LegalConsentState build() {
    if (initialStateOverride != null) {
      return initialStateOverride!;
    }
    unawaited(load());
    return const LegalConsentState(isLoaded: false);
  }

  Future<void> load() async {
    final repo = ref.read(legalConsentRepositoryProvider);
    final loaded = await repo.load();
    if (!ref.mounted) return;
    state = loaded;
  }

  Future<void> acceptLegalTerms({int? version}) async {
    final targetVersion = version ?? LegalDocuments.legalDocsVersion;
    final nowIso = _nowUtc().toUtc().toIso8601String();
    final repo = ref.read(legalConsentRepositoryProvider);
    await repo.saveLegalAcceptance(
      version: targetVersion,
      acceptedAtUtcIso: nowIso,
      ageConfirmed13Plus: true,
    );
    if (!ref.mounted) return;
    state = state.copyWith(
      isLoaded: true,
      acceptedVersion: targetVersion,
      acceptedAtUtcIso: nowIso,
      ageConfirmed13Plus: true,
    );
  }

  Future<void> setAdPreference(AdPersonalizationPreference preference) async {
    final nowIso = _nowUtc().toUtc().toIso8601String();
    final repo = ref.read(legalConsentRepositoryProvider);
    await repo.saveAdPreference(
      preference: preference,
      updatedAtUtcIso: nowIso,
    );
    if (!ref.mounted) return;
    state = state.copyWith(
      isLoaded: true,
      adPreference: preference,
      adPreferenceUpdatedAtUtcIso: nowIso,
    );
  }

  Future<void> clear() async {
    final repo = ref.read(legalConsentRepositoryProvider);
    await repo.clear();
    if (!ref.mounted) return;
    state = const LegalConsentState(isLoaded: true);
  }
}

final legalConsentProvider =
    NotifierProvider<LegalConsentNotifier, LegalConsentState>(
  LegalConsentNotifier.new,
);

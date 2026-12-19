import 'dart:async';

import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/config/legal_documents.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_repository.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/auth/domain/auth_link_result.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepo implements AuthRepository {
  final _controller = StreamController<User?>.broadcast();
  @override
  bool isAuthenticated = true;
  @override
  bool isGoogleLinked = false;
  @override
  String? linkedEmail;
  @override
  User? get currentUser => null;
  @override
  Stream<User?> authStateChanges() => _controller.stream;
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'token';
  @override
  Future<AuthLinkResult> linkWithGoogle() async => const AuthLinkSuccess();
  @override
  Future<AuthLinkResult> signInWithGoogle() async => const AuthLinkSuccess();
  @override
  Future<void> signInAnonymously() async {}
  @override
  Future<void> signInWithConflictCredential(AuthCredential credential) async {}
  @override
  Future<void> signOutAndResetToAnonymous() async {}
  @override
  Future<AuthLinkResult> reauthenticateGoogle() async =>
      const AuthLinkSuccess();
  @override
  Future<void> deleteFirebaseUser() async {}
  @override
  Future<void> completeAccountDeletionAndReset() async {
    isAuthenticated = false;
    _controller.add(null);
  }
}

class _FakeProfileApiClient implements ProfileApiClient {
  @override
  Future<bool> deleteProfile() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMatchHistoryRepo implements MatchHistoryRepository {
  @override
  Future<void> add(MatchHistoryEntry entry) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => [];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SharedPreferencesLegalConsentRepository & LegalConsentNotifier', () {
    test('varsayılan değerler boş ve yasal onay gerektirir', () async {
      const repo = SharedPreferencesLegalConsentRepository();
      final state = await repo.load();

      expect(state.isLoaded, isTrue);
      expect(state.acceptedVersion, 0);
      expect(state.acceptedAtUtcIso, isNull);
      expect(state.ageConfirmed13Plus, isFalse);
      expect(state.adPreference, AdPersonalizationPreference.unset);
      expect(state.adPreferenceUpdatedAtUtcIso, isNull);
      expect(state.isLegalAccepted, isFalse);
      expect(state.needsLegalConsent, isTrue);
      expect(state.needsAdConsent, isFalse);
    });

    test('kabul ve reklam tercihi kalıcı olarak yazılıp geri okunur', () async {
      final fixedTime = DateTime.utc(2026, 6, 15, 10, 30);
      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(nowUtc: () => fixedTime),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(legalConsentProvider.notifier).load();
      await container.read(legalConsentProvider.notifier).acceptLegalTerms();

      var state = container.read(legalConsentProvider);
      expect(state.acceptedVersion, LegalDocuments.legalDocsVersion);
      expect(state.acceptedAtUtcIso, fixedTime.toIso8601String());
      expect(state.ageConfirmed13Plus, isTrue);
      expect(state.isLegalAccepted, isTrue);
      expect(state.needsLegalConsent, isFalse);
      expect(state.needsAdConsent, isTrue);

      await container
          .read(legalConsentProvider.notifier)
          .setAdPreference(AdPersonalizationPreference.nonPersonalized);

      state = container.read(legalConsentProvider);
      expect(state.adPreference, AdPersonalizationPreference.nonPersonalized);
      expect(state.adPreferenceUpdatedAtUtcIso, fixedTime.toIso8601String());
      expect(state.needsAdConsent, isFalse);
      expect(state.isNonPersonalizedAds, isTrue);

      // Yeni container ile SharedPreferences'tan tekrar okuma
      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      await container2.read(legalConsentProvider.notifier).load();
      final reloaded = container2.read(legalConsentProvider);
      expect(reloaded.acceptedVersion, LegalDocuments.legalDocsVersion);
      expect(reloaded.ageConfirmed13Plus, isTrue);
      expect(reloaded.adPreference, AdPersonalizationPreference.nonPersonalized);
    });

    test('kayıtlı sürüm legalDocsVersion değerinden küçükse yeniden sorulur',
        () async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesLegalConsentRepository.keyAcceptedVersion:
            LegalDocuments.legalDocsVersion - 1,
        SharedPreferencesLegalConsentRepository.keyAcceptedAtUtc:
            '2025-01-01T00:00:00.000Z',
        SharedPreferencesLegalConsentRepository.keyAgeConfirmed13Plus: true,
        SharedPreferencesLegalConsentRepository.keyAdPreference: 'personalized',
      });

      const repo = SharedPreferencesLegalConsentRepository();
      final loaded = await repo.load();

      expect(loaded.isLegalAccepted, isFalse);
      expect(loaded.needsLegalConsent, isTrue);
      expect(loaded.needsAdConsent, isFalse);
    });

    test('hesap silme yasal onay ve bekleyen reklam token anahtarlarını temizler',
        () async {
      final prefsStore = const SharedPreferencesPendingAdClaimStore();
      await prefsStore.save(
        PendingAdClaim.token(
          token: 'test-token',
          placement: AdPlacement.storeCoins,
          expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final fakeLegalRepo = FakeLegalConsentRepository(
        initialState: LegalConsentState.accepted(
          adPreference: AdPersonalizationPreference.personalized,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          profileApiClientProvider.overrideWithValue(_FakeProfileApiClient()),
          matchHistoryRepositoryProvider
              .overrideWithValue(_FakeMatchHistoryRepo()),
          legalConsentRepositoryProvider.overrideWithValue(fakeLegalRepo),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(
                adPreference: AdPersonalizationPreference.personalized,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ok =
          await container.read(authNotifierProvider.notifier).deleteAccount();

      expect(ok, isTrue);
      expect(fakeLegalRepo.clearCallCount, 1);
      final legalState = container.read(legalConsentProvider);
      expect(legalState.acceptedVersion, 0);
      expect(legalState.ageConfirmed13Plus, isFalse);
      expect(legalState.adPreference, AdPersonalizationPreference.unset);
      expect(await prefsStore.load(), isNull);
    });
  });
}

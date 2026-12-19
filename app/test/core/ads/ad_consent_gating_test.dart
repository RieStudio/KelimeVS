import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_repository.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class _OnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

void main() {
  group('Reklam Gating ve npa=1 Kuralları', () {
    test('reklam tercihi unset iken initialize ve preloadIfReady çalışmaz',
        () async {
      final fakeService = FakeAdService(
        initialAdPreference: AdPersonalizationPreference.unset,
        initialRewardedStatus: AdRewardedLoadStatus.idle,
      );
      final container = ProviderContainer(
        overrides: [
          networkStatusProvider.overrideWith(_OnlineNetworkNotifier.new),
          adServiceProvider.overrideWithValue(fakeService),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(
                adPreference: AdPersonalizationPreference.unset,
              ),
            ),
          ),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adConsentProvider.notifier).initialize();
      await container.read(adRewardControllerProvider.notifier).preloadIfReady();

      expect(fakeService.initializeCallCount, 0);
      expect(fakeService.preloadRewardedCallCount, 0);
      expect(container.read(adConsentProvider).isSdkInitialized, isFalse);
    });

    test('GoogleMobileAdsService.buildAdRequest kişiselleştirilmemişte npa=1 gönderir',
        () {
      final service = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        updateRequestConfig: (_) async {},
        requestConsentInfoUpdate: (_) async {},
        loadAndShowConsentFormIfRequired: () async {},
        canRequestAds: () async => true,
        getPrivacyOptionsStatus: () async =>
            PrivacyOptionsRequirementStatus.notRequired,
        initializeMobileAds: () async {},
        showPrivacyOptionsForm: () async {},
      );

      service.setAdPersonalizationPreference(
        AdPersonalizationPreference.nonPersonalized,
      );
      final npaRequest = service.buildAdRequest();
      expect(npaRequest.extras, {'npa': '1'});

      service.setAdPersonalizationPreference(
        AdPersonalizationPreference.personalized,
      );
      final personalizedRequest = service.buildAdRequest();
      expect(personalizedRequest.extras, isNull);
    });

    test('tercih değiştiğinde önbellekteki reklamlar temizlenir ve yeniden istenir',
        () async {
      final fakeService = FakeAdService(
        initialAdPreference: AdPersonalizationPreference.personalized,
        initialBannerLoaded: true,
        initialRewardedStatus: AdRewardedLoadStatus.ready,
      );
      final fakeRepo = FakeLegalConsentRepository(
        initialState: LegalConsentState.accepted(
          adPreference: AdPersonalizationPreference.personalized,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          legalConsentRepositoryProvider.overrideWithValue(fakeRepo),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(
                adPreference: AdPersonalizationPreference.personalized,
              ),
            ),
          ),
          adServiceProvider.overrideWithValue(fakeService),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adConsentProvider.notifier).initialize();
      expect(fakeService.initializeCallCount, 1);

      await container
          .read(adConsentProvider.notifier)
          .onAdPreferenceChanged(AdPersonalizationPreference.nonPersonalized);

      expect(fakeService.resetCachedAdsCallCount, 1);
      expect(
        fakeService.adPersonalizationPreference,
        AdPersonalizationPreference.nonPersonalized,
      );
      expect(fakeService.isBannerLoadedListenable.value, isFalse);
    });
  });
}
